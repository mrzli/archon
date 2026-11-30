require_relative 'workspace_helpers'

Workspaces = Archon::Workspaces
Tmux = Archon::WorkspacesTmux

test('uniform project layout rolls back each failed creation operation') do
  definition = { session: 'project', directory: '/fixture/space dir' }
  expected = [
    ['new-session', '-d', '-s', 'project', '-c', definition[:directory], '-n', 'shell'],
    ['set-option', '-t', '=project:', '@archon-managed', '1'],
    ['set-option', '-t', '=project:', '@archon-project', definition[:directory]],
    ['new-window', '-t', '=project', '-c', definition[:directory], '-n', 'claude'],
    ['send-keys', '-t', '=project:claude', Workspaces::CLAUDE_COMMAND, 'Enter']
  ]
  expected.concat([['select-window', '-t', '=project:shell']])
  calls = []
  result = Tmux.create_project_session(->(_, arguments) { calls << arguments; 0 }, definition, ai: 'claude')
  equal({ status: 0 }, result)
  equal expected, calls
  expected.each_index do |failed_index|
    calls = []
    run = ->(_, arguments) { calls << arguments; calls.length == failed_index + 1 ? 1 : 0 }
    result = Tmux.create_project_session(run, definition, ai: 'claude')
    equal 1, result[:status]
    equal failed_index.zero? ? nil : 0, result[:cleanup_status]
    equal expected.take(failed_index + 1) + (failed_index.zero? ? [] : [%w[kill-session -t =project]]), calls
  end
  result = Tmux.create_project_session(->(_, args) { args.first == 'new-session' ? 0 : 1 }, definition, ai: 'claude')
  equal({ status: 1, cleanup_status: 1 }, result)
end


test('AI options and removed group options are validated before any operation') do
  equal({ action: 'start', ai: 'claude' }, Workspaces.parse_arguments(['start'], command: Tmux::COMMAND))
  equal({ action: 'start', ai: 'codex' }, Workspaces.parse_arguments(%w[start --ai codex], command: Tmux::COMMAND))
  equal({ action: 'restart', ai: 'codex' }, Workspaces.parse_arguments(%w[restart --ai codex], command: Tmux::COMMAND))
  [%w[start --ai], %w[start --ai unknown], %w[start --ai claude --ai codex],
   %w[start -g current], %w[stop --ai codex], %w[stop -g projects]].each do |arguments|
    operation = ->(*_, **_) { raise 'must not perform operations' }
    equal 2, Tmux.run_workspaces_tmux(arguments, run: operation, capture: operation, picker: operation)
  end
end

test('tmux uses folder names and rejects duplicate names including reserved-character collisions') do
  definitions = Tmux.project_definitions(['/cloned/a.b', '/cloned/plain project', '/personal/one/app'])
  equal ['a-b', 'plain project', 'app'], definitions.map { |definition| definition[:session] }
  raises(/conflicts between projects/) { Tmux.project_definitions(['/cloned/app', '/personal/one/app']) }
  raises(/conflicts between projects/) { Tmux.project_definitions(['/cloned/a.b', '/personal/one/a:b']) }
end

test('tmux selects projects, creates uniform Claude windows and preserves them on repeated starts') do
  fixture do |fixture|
    first = workspace_directory(fixture, 'cloned/space project')
    second = workspace_directory(fixture)
    ENV['TMW_TMUX_STATE'] = File.join(fixture[:root], 'tmux')
    picker = workspace_picker([first, second])
    2.times do
      equal 0, Tmux.run_workspaces_tmux(%w[start --ai claude], home: fixture[:home], environment: {}, tty: false, picker: picker)
    end
    definitions = Tmux.project_definitions([first, second])
    definitions.each do |definition|
      directory = File.join(ENV['TMW_TMUX_STATE'], 'sessions', definition[:session])
      equal %w[shell claude], File.readlines(File.join(directory, 'windows')).map { |line| line.split("\t").first }
      assert File.read(File.join(directory, 'commands')).include?(Workspaces::CLAUDE_COMMAND)
      equal definition[:directory], File.read(File.join(directory, 'root')).strip
    end
    calls = File.read(File.join(ENV['TMW_TMUX_STATE'], 'calls'))
    equal 2, calls.scan(' new-session ').length
    assert !calls.include?('attach-session')
  end
end

test('start continues after failures, reports failed cleanup, skips vanished directories, and can retry') do
  fixture do |fixture|
    projects = ['cloned/one', 'cloned/two', 'cloned/missing'].map { |path| File.join(fixture[:home], 'projects', path) }
    projects.first(2).each { |path| FileUtils.mkdir_p(path) }
    definitions = Tmux.project_definitions(projects)
    sessions = Set.new
    fail_start = true
    backend = {
      resource_label: 'tmux session', has_session: ->(definition) { sessions.include?(definition[:session]) },
      create_project_session: ->(definition) {
        if definition == definitions.first && fail_start
          { status: 1, cleanup_status: 1 }
        else
          sessions.add(definition[:session]); { status: 0 }
        end
      }
    }
    status, _, error = capture { Workspaces.start_projects(definitions, backend) }
    equal 1, status
    assert error.include?('Failed to clean up') && error.include?('Skipping')
    equal Set[definitions[1][:session]], sessions
    fail_start = false
    equal 0, Workspaces.start_projects(definitions, backend)
    equal Set.new(definitions.first(2).map { |definition| definition[:session] }), sessions
  end
end

test('attachment focuses the first selected existing project and propagates failure') do
  definitions = Tmux.project_definitions(['/one', '/two'])
  calls = []
  backend = { has_session: ->(definition) { definition == definitions.last }, attach_session: ->(definition) { calls << definition; 7 } }
  equal 7, Workspaces.attach_after_start(definitions, backend)
  equal [definitions.last], calls
  backend[:has_session] = ->(_) { false }
  equal 0, Workspaces.attach_after_start(definitions, backend)
end

test('signaled subprocesses become operational failures for execution and capture') do
  fixture do |fixture|
    write_executable(File.join(fixture[:bin], 'tmux'), "#!/bin/sh\nkill -TERM \"$$\"\n")
    equal 1, Workspaces.run_command('tmux', [])
    equal 1, Workspaces.capture_command('tmux', [])[:status]
  end
end

test('stop closes only tagged sessions, ignores saved state and discovery, continues after failure, and tolerates absent servers') do
  fixture do |fixture|
    state = File.join(ENV['XDG_STATE_HOME'], 'archon/workspaces/tmux.json')
    FileUtils.mkdir_p(File.dirname(state))
    File.write(state, '{broken state}')
    calls = []
    run = ->(command, arguments) { calls << [command, arguments]; arguments.last == '=first' ? 7 : 0 }
    context = { home: fixture[:home], environment: {}, picker: ->(*_, **_) { raise 'must not pick' }, run: run }
    capture = ->(*_) { { status: 0, output: "first\t1\nunrelated\t\narchon-lookalike\t\nlast\t1\n" } }
    equal 1, Tmux.run_workspaces_tmux(['stop'], **context, capture: capture)
    equal [['tmux', %w[kill-session -t =first]], ['tmux', %w[kill-session -t =last]]], calls
    calls.clear
    ['no server running', 'no sessions', 'error connecting to /fixture (No such file or directory)',
     'server exited unexpectedly'].each do |message|
      equal 0, Tmux.run_workspaces_tmux(['stop'], **context, capture: ->(*_) { { status: 1, output: message } })
    end
    ['permission denied', 'error connecting to /fixture (Operation not permitted)', ''].each do |message|
      equal 1, Tmux.run_workspaces_tmux(['stop'], **context, capture: ->(*_) { { status: 1, output: message } })
    end
    equal [], calls
    equal '{broken state}', File.read(state)
  end
end

test('starting refuses an untagged name collision and preserves the existing session') do
  calls = []
  run = ->(command, arguments, **_) { calls << [command, arguments]; 0 }
  definition = { session: 'archon-name', directory: '/project' }
  backend = Tmux.create_tmux(run: run, capture: ->(*_) { { status: 0, output: '' } }, ai: 'claude')
  raises(/not managed by Archon/) { backend[:has_session].call(definition) }
  equal [['tmux', %w[has-session -t =archon-name]]], calls
  backend = Tmux.create_tmux(run: run, capture: ->(_, args) { { status: 0, output: args.last == '@archon-managed' ? '1' : '/project' } }, ai: 'claude')
  equal true, backend[:has_session].call(definition)
  backend = Tmux.create_tmux(run: run, capture: ->(_, args) { { status: 0, output: args.last == '@archon-managed' ? '1' : '/other/project' } }, ai: 'claude')
  raises(/belongs to another project/) { backend[:has_session].call(definition) }
end

test('stop removes tagged sessions after project deletion and preserves untagged lookalikes') do
  fixture do |fixture|
    project = workspace_directory(fixture)
    ENV['TMW_TMUX_STATE'] = File.join(fixture[:root], 'tmux')
    context = { home: fixture[:home], environment: {}, tty: false, picker: workspace_picker([project]) }
    equal 0, Tmux.run_workspaces_tmux(['start'], **context)
    root = File.join(ENV['TMW_TMUX_STATE'], 'sessions')
    FileUtils.mkdir_p(File.join(root, 'archon-unmanaged'))
    FileUtils.rm_rf(File.join(fixture[:home], 'projects'))
    2.times { equal 0, Tmux.run_workspaces_tmux(['stop'], **context) }
    equal ['archon-unmanaged'], Dir.children(root)
    # Stopping right after the last session closed meets a server that is still shutting down.
    ENV['TMW_TMUX_EXIT_RACE'] = '1'
    system('tmux', 'kill-session', '-t', '=archon-unmanaged', exception: true)
    equal 0, Tmux.run_workspaces_tmux(['stop'], **context)
    assert !File.exist?(File.join(ENV['TMW_TMUX_STATE'], 'exiting'))
  end
end

test('tmux kill shuts down the whole server including untagged sessions and repeats safely') do
  fixture do |fixture|
    project = workspace_directory(fixture)
    ENV['TMW_TMUX_STATE'] = File.join(fixture[:root], 'tmux')
    context = { home: fixture[:home], environment: {}, tty: false, picker: workspace_picker([project]) }
    equal 0, Tmux.run_workspaces_tmux(['start'], **context)
    FileUtils.mkdir_p(File.join(ENV['TMW_TMUX_STATE'], 'sessions/unrelated'))
    2.times { equal 0, run_archon(%w[w t kill])[:status] }
    assert !File.exist?(File.join(ENV['TMW_TMUX_STATE'], 'sessions'))
  end
end

test('tmux kill distinguishes absent servers from errors and detaches before closing its calling pane') do
  calls = []
  %w[stop kill restart].each do |action|
    equal 7, Tmux.run_workspaces_tmux([action], environment: { 'TMUX' => 'fixture' }, stop_detached: ->(args, _) { calls << args; 7 })
  end
  equal [%w[stop], %w[kill], %w[restart]], calls
  ['no server running', 'no sessions', 'error connecting to /fixture (No such file or directory)',
   'server exited unexpectedly'].each do |message|
    equal 0, Tmux.run_workspaces_tmux(['kill'], environment: {}, capture: ->(_, args) { equal ['kill-server'], args; { status: 1, output: message } })
  end
  equal 1, Tmux.run_workspaces_tmux(['kill'], environment: {}, capture: ->(*_) { { status: 1, output: 'permission denied' } })
  operation = ->(*_, **_) { raise 'must not perform any operation' }
  [%w[stop extra], %w[kill extra], %w[kill --ai codex], %w[kill -g current], %w[restart extra]].each do |arguments|
    equal 2, Tmux.run_workspaces_tmux(arguments, capture: operation, picker: operation)
  end
end

test('tmux restart stops managed sessions, waits for an exiting server and restarts the saved selection without the checklist') do
  fixture do |fixture|
    projects = %w[cloned/one cloned/two].map { |relative| workspace_directory(fixture, relative) }
    ENV['TMW_TMUX_STATE'] = File.join(fixture[:root], 'tmux')
    context = { home: fixture[:home], environment: {}, tty: false }
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: workspace_picker(projects))
    root = File.join(ENV['TMW_TMUX_STATE'], 'sessions')
    File.write(File.join(root, 'one', 'marker'), 'old session')
    # Closing the last session leaves a server that is still shutting down.
    ENV['TMW_TMUX_EXIT_RACE'] = '1'
    no_picker = ->(*_, **_) { raise 'restart must not show the checklist' }
    2.times { equal 0, Tmux.run_workspaces_tmux(%w[restart --ai codex], **context, picker: no_picker) }
    equal %w[one two], Dir.children(root).sort
    assert !File.exist?(File.join(root, 'one', 'marker'))
    assert File.read(File.join(root, 'one', 'commands')).include?('codex resume --last')
    calls = File.read(File.join(ENV['TMW_TMUX_STATE'], 'calls'))
    equal 6, calls.scan(' new-session ').length
    equal 4, calls.scan(' kill-session ').length
    run = ->(command, arguments, **_) { arguments.first == 'kill-session' ? 1 : Workspaces.run_command(command, arguments) }
    equal 1, Tmux.run_workspaces_tmux(['restart'], **context, picker: no_picker, run: run)
    equal 6, File.read(File.join(ENV['TMW_TMUX_STATE'], 'calls')).scan(' new-session ').length
  end
end

test('tmux restart runs independently inside tmux and reports its own failure message') do
  fixture do |fixture|
    project = workspace_directory(fixture)
    ENV['TMW_TMUX_STATE'] = File.join(fixture[:root], 'tmux')
    selection_path = Archon::WorkspaceProjects.selection_path('tmux', home: fixture[:home], state_home: ENV['XDG_STATE_HOME'])
    Archon::WorkspaceProjects.save_selection(selection_path, { 'projects' => [project] })
    result = run_archon(%w[w t restart], 'TMUX' => 'fixture-server')
    equal 0, result[:status]
    assert result[:stdout].include?('Restarting workspaces independently')
    assert File.directory?(File.join(ENV['TMW_TMUX_STATE'], 'sessions', 'project'))
    result = run_archon(%w[w t restart], 'TMUX' => 'fixture-server', 'TMW_TMUX_FAIL_COMMAND' => 'kill-session')
    equal 1, result[:status]
    assert result[:stderr].include?('Workspace restart failed; see')
  end
end

test('tmux reattaches after a restart closes the attached client') do
  fixture do |fixture|
    project = workspace_directory(fixture)
    ENV['TMW_TMUX_STATE'] = File.join(fixture[:root], 'tmux')
    marker = File.join(ENV['XDG_STATE_HOME'], 'archon/workspaces-tmux-restart.json')
    attaches = 0
    run = lambda do |command, arguments, **options|
      return Workspaces.run_command(command, arguments, **options) unless arguments.first == 'attach-session'
      attaches += 1
      Archon::Workspaces.mark_restart(marker, started_at: Time.now.to_f, finished: true) if attaches == 1
      0
    end
    equal 0, Tmux.run_workspaces_tmux(['start'], home: fixture[:home], picker: workspace_picker([project]), environment: {}, tty: true, run: run)
    equal 2, attaches
  end
end

def tmux_sync_fixture
  fixture do |fixture|
    projects = %w[cloned/a cloned/b cloned/c].map { |relative| workspace_directory(fixture, relative) }
    ENV['TMW_TMUX_STATE'] = File.join(fixture[:root], 'tmux')
    context = { home: fixture[:home], environment: {}, tty: false }
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: workspace_picker(projects.first(2)))
    # A session that Archon did not create.
    FileUtils.mkdir_p(File.join(ENV['TMW_TMUX_STATE'], 'sessions', 'unmanaged'))
    selection_path = Archon::WorkspaceProjects.selection_path('tmux', home: fixture[:home], state_home: ENV['XDG_STATE_HOME'])
    yield fixture, projects, context, selection_path
  end
end

def tmux_sessions
  Dir.children(File.join(ENV['TMW_TMUX_STATE'], 'sessions')).sort
end

test('tmux start pre-checks open projects, opens and closes after confirmation, and saves the open set') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    a, b, c = projects
    Archon::WorkspaceProjects.save_selection(selection_path, { 'projects' => [a] })
    shown = []
    asked = []
    equal 0, Tmux.run_workspaces_tmux(%w[start --ai codex], **context, picker: recording_picker([b, c], shown),
                                      confirm: ->(labels) { asked << labels; true })
    equal [[a, b]], shown
    equal [['cloned/a']], asked
    equal %w[b c unmanaged], tmux_sessions
    equal [b, c], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
    equal 'codex', File.readlines(File.join(ENV['TMW_TMUX_STATE'], 'sessions/c/windows')).last.split("\t").first
    calls = File.read(File.join(ENV['TMW_TMUX_STATE'], 'calls'))
    assert !calls.include?('attach-session') && !calls.include?('switch-client'), 'start changed the view'
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([b, c], shown), confirm: no_confirmation)
    equal [b, c], shown.last
    equal %w[b c unmanaged], tmux_sessions
  end
end

test('tmux start opens without confirmation, closes everything on request and leaves unmanaged sessions') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker(projects, []), confirm: no_confirmation)
    equal %w[a b c unmanaged], tmux_sessions
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([], []), confirm: ->(_) { true })
    equal %w[unmanaged], tmux_sessions
    equal [], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

test('tmux start declined confirmation and cancellation change nothing') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    saved = File.read(selection_path)
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([projects[2]], []), confirm: ->(_) { false })
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker(nil, []), confirm: no_confirmation)
    equal %w[a b unmanaged], tmux_sessions
    equal saved, File.read(selection_path)
  end
end

test('tmux start pre-checks the saved selection and creates the sessions when no server is running') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    a, b, c = projects
    FileUtils.rm_rf(File.join(ENV['TMW_TMUX_STATE'], 'sessions'))
    shown = []
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([a, c], shown), confirm: no_confirmation)
    equal [[a, b]], shown
    equal %w[a c], tmux_sessions
    equal [a, c], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

test('tmux start pre-checks the saved selection while the server runs without managed sessions') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    a, b, c = projects
    FileUtils.rm_rf([File.join(ENV['TMW_TMUX_STATE'], 'sessions/a'), File.join(ENV['TMW_TMUX_STATE'], 'sessions/b')])
    shown = []
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([a, c], shown), confirm: no_confirmation)
    equal [[a, b]], shown
    equal %w[a c unmanaged], tmux_sessions
    equal [a, c], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

test('tmux start with nothing checked and no server running neither attaches nor fails') do
  tmux_sync_fixture do |_, _, context, selection_path|
    FileUtils.rm_rf(File.join(ENV['TMW_TMUX_STATE'], 'sessions'))
    run = ->(*) { raise 'must not run tmux' }
    equal 0, Tmux.run_workspaces_tmux(['start'], **context.merge(tty: true), run: run, picker: recording_picker([], []), confirm: no_confirmation)
    equal [], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

test('tmux start attaches after syncing outside tmux, to the first checked project, and not after a failure') do
  tmux_sync_fixture do |_, projects, context, _|
    _, b, c = projects
    attached = []
    run = lambda do |command, arguments, **options|
      next attached.push(arguments.last) && 0 if arguments.first == 'attach-session'
      Workspaces.run_command(command, arguments, **options)
    end
    equal 0, Tmux.run_workspaces_tmux(['start'], **context.merge(tty: true), run: run, picker: recording_picker([c, b], []), confirm: ->(_) { true })
    equal ['=c'], attached
    equal %w[b c unmanaged], tmux_sessions
    equal 0, Tmux.run_workspaces_tmux(['start'], **context.merge(tty: true), run: run, picker: recording_picker([c, b], []), confirm: no_confirmation)
    equal %w[=c =c], attached
    failing = lambda do |command, arguments, **options|
      next 1 if arguments.first == 'kill-session'
      run.call(command, arguments, **options)
    end
    status, = capture do
      Tmux.run_workspaces_tmux(['start'], **context.merge(tty: true), run: failing, picker: recording_picker([c], []), confirm: ->(_) { true })
    end
    equal 1, status
    equal 2, attached.length
  end
end

test('tmux start reports a failed close, keeps that project and continues') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    calls = []
    real = Archon::Workspaces.method(:run_command)
    run = lambda do |command, arguments, **options|
      calls << arguments
      arguments == %w[kill-session -t =a] ? 1 : real.call(command, arguments, **options)
    end
    status, = capture do
      Tmux.run_workspaces_tmux(['start'], **context, run: run, picker: recording_picker([], []), confirm: ->(_) { true })
    end
    equal 1, status
    equal [%w[kill-session -t =a], %w[kill-session -t =b]], calls.select { |arguments| arguments.first == 'kill-session' }
    equal %w[a unmanaged], tmux_sessions
    equal [projects.first], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

test('tmux start reports a project whose session name is taken, opens and closes the rest, and keeps it saved') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    _, b, c = projects
    # An unmanaged session holds the name that project c needs.
    FileUtils.mkdir_p(File.join(ENV['TMW_TMUX_STATE'], 'sessions', 'c'))
    status, _, error = capture do
      Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([b, c], []), confirm: ->(_) { true })
    end
    equal 1, status
    assert error.include?('cloned/c') && error.include?('not managed by Archon'), error
    equal %w[b c unmanaged], tmux_sessions
    assert !File.exist?(File.join(ENV['TMW_TMUX_STATE'], 'sessions/c/managed')), 'start took over the unmanaged session'
    equal [b, c], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

def tmux_inside_session(context, session)
  FileUtils.mkdir_p(File.join(ENV['TMW_TMUX_STATE'], 'panes'))
  File.write(File.join(ENV['TMW_TMUX_STATE'], 'panes', '%1'), session)
  context.merge(environment: { 'TMUX' => '/tmp/fake,1,0', 'TMUX_PANE' => '%1' })
end

test('tmux start run from a session it closes saves the result before closing that session last') do
  tmux_sync_fixture do |_, _, context, selection_path|
    real = Archon::Workspaces.method(:run_command)
    kills = []
    run = lambda do |command, arguments, **options|
      if arguments.first == 'kill-session'
        kills << [arguments.last, Archon::WorkspaceProjects.load_selection(selection_path)['projects']]
      end
      real.call(command, arguments, **options)
    end
    _, output, = capture do
      equal 0, Tmux.run_workspaces_tmux(['start'], **tmux_inside_session(context, 'a'), run: run,
                                        picker: recording_picker([], []), confirm: ->(_) { true })
    end
    equal ['=b', '=a'], kills.map(&:first)
    equal [], kills.last.last
    assert output.include?('Closing cloned/a last, because this command may run in it.'), output
    equal %w[unmanaged], tmux_sessions
  end
end

test('tmux start keeps the calling session saved when closing it fails') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    real = Archon::Workspaces.method(:run_command)
    run = ->(command, arguments, **options) { arguments == %w[kill-session -t =a] ? 1 : real.call(command, arguments, **options) }
    status, = capture do
      Tmux.run_workspaces_tmux(['start'], **tmux_inside_session(context, 'a'), run: run,
                               picker: recording_picker([], []), confirm: ->(_) { true })
    end
    equal 1, status
    equal %w[a unmanaged], tmux_sessions
    equal [projects.first], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

test('tmux start lists an open project whose folder is gone as missing, keeps it while checked and closes it when unchecked') do
  tmux_sync_fixture do |_, projects, context, selection_path|
    a, b, c = projects
    FileUtils.rm_rf([a, c])
    shown = []
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: listing_picker([a, b], shown), confirm: no_confirmation)
    equal [{ projects: [a, b], missing: [a], checked: [a, b] }], shown
    equal %w[a b unmanaged], tmux_sessions
    equal [a, b], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
    asked = []
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: listing_picker([b], shown), confirm: ->(labels) { asked << labels; true })
    equal [['cloned/a (missing)']], asked
    equal %w[b unmanaged], tmux_sessions
    equal [b], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
    equal 0, Tmux.run_workspaces_tmux(['start'], **context, picker: listing_picker([b], shown), confirm: no_confirmation)
    equal({ projects: [b], missing: [], checked: [b] }, shown.last)
  end
end

test('tmux start rejects newly checked projects whose session names conflict before changing anything') do
  tmux_sync_fixture do |fixture, projects, context, selection_path|
    _, b, c = projects
    other = workspace_directory(fixture, 'personal/owner/c')
    saved = File.read(selection_path)
    status, _, error = capture do
      Tmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([b, c, other], []), confirm: no_confirmation)
    end
    equal 1, status
    assert error.include?('conflicts between projects'), error
    equal %w[a b unmanaged], tmux_sessions
    equal saved, File.read(selection_path)
  end
end

test('closing confirmation lists the projects and accepts only an explicit yes') do
  { "y\n" => true, "YES\n" => true, "\n" => false, "n\n" => false, '' => false }.each do |answer, expected|
    output = StringIO.new
    equal expected, Workspaces.confirm_closing(%w[cloned/a cloned/b], input: StringIO.new(answer), output: output)
    assert output.string.include?('cloned/a') && output.string.include?('[y/N]'), output.string
  end
end
