require_relative 'workspace_helpers'

Herdr = Archon::WorkspacesHerdr

def herdr_fixture
  fixture do |fixture|
    path = File.join(fixture[:root], 'herdr-state.json')
    File.write(path, JSON.generate(running: false, workspaces: [], calls: [], next_id: 0, attachments: 0))
    ENV['HERDR_TEST_STATE'] = path
    yield fixture, path
  end
end

def herdr_state(path)
  JSON.parse(File.read(path))
end

def update_herdr_state(path)
  state = herdr_state(path)
  yield state
  File.write(path, JSON.generate(state))
end

def seed_herdr_workspaces(path, labels)
  update_herdr_state(path) do |state|
    state['running'] = true
    state['next_id'] = labels.length
    state['workspaces'] = labels.each_with_index.map do |label, index|
      { 'workspace_id' => "w#{(index + 1) * 7}", 'label' => label, 'tabs' => [] }
    end
  end
end

test('every failed Herdr creation step rolls back only its newly returned workspace ID') do
  definition = { session: 'example', directory: '/fixture/project', label: 'project' }
  created = { 'workspace' => { 'workspace_id' => 'w401', 'label' => 'example' },
              'tab' => { 'tab_id' => 'w401:t709' }, 'root_pane' => { 'pane_id' => 'w401:p901' } }
  operations = []
  request = ->(arguments) { operations << arguments; created }
  tabs = Archon::Workspaces.project_tabs(ai: 'claude')
  equal 0, Herdr.create_workspace(definition, tabs, request)[:status]
  operations.each_index do |failed_index|
    calls = []
    request = lambda do |arguments|
      calls << arguments
      raise 'injected failure' if calls.length == failed_index + 1
      created
    end
    result = Herdr.create_workspace(definition, tabs, request)
    equal 1, result[:status]
    equal failed_index.zero? ? nil : 0, result[:cleanup_status]
    expected = operations.take(failed_index + 1)
    expected += [%w[workspace close w401]] unless failed_index.zero?
    equal expected, calls
  end
  request = ->(arguments) { raise 'injected failure' unless arguments.first(2) == %w[workspace create]; created }
  equal 1, Herdr.create_workspace(definition, tabs, request)[:cleanup_status]
  calls = []
  result = Herdr.create_workspace(definition, tabs, ->(arguments) { calls << arguments; created }) { raise 'cannot save IDs' }
  equal({ status: 1, cleanup_status: 0 }, result)
  equal %w[workspace close w401], calls.last
end

test('Herdr JSON capture separates successful stdout from diagnostic stderr') do
  herdr_fixture do |fixture, _|
    write_executable(File.join(fixture[:bin], 'herdr'), <<~'SH')
      #!/bin/sh
      echo 'configuration diagnostic' >&2
      printf '%s\n' '{"sessions":[]}'
    SH
    equal 0, Herdr.run_workspaces_herdr(['stop'], environment: {})
  end
end

test('Herdr existing tool recovery only submits commands to a single idle shell pane') do
  [
    ['codex', 1, nil, 100, 'bash', 'codex resume --last'],
    ['claude', 1, nil, 100, 'bash', Archon::Workspaces::CLAUDE_COMMAND],
    ['nvim', 1, nil, 100, 'bash', nil],
    ['codex', 1, nil, 200, 'bash', nil],
    ['codex', 1, 'codex', 100, 'bash', nil],
    ['shell', 1, nil, 100, 'bash', nil],
    ['codex', 2, nil, 100, 'bash', nil],
    ['claude', 1, nil, 100, 'claude', nil],
    ['codex', 1, nil, 100, 'zsh', nil]
  ].each do |label, count, agent, foreground, process_name, expected|
    submitted = []
    request = lambda do |args|
      case args.first(2)
      when %w[tab list] then { 'tabs' => [{ 'tab_id' => 't1', 'label' => label, 'pane_count' => count }] }
      when %w[pane list] then { 'panes' => [{ 'tab_id' => 't1', 'pane_id' => 'p1', 'agent' => agent }] }
      when %w[pane process-info]
        assert !agent, 'native restore must not require a live shell'
        { 'process_info' => { 'shell_pid' => 100, 'foreground_process_group_id' => foreground,
                              'foreground_processes' => [{ 'pid' => 100, 'name' => process_name }] } }
      when %w[pane run] then submitted << args.last
      else raise "Unexpected command: #{args.inspect}"
      end
    end
    equal({ status: 0 }, Herdr.start_existing_tools('w1', request))
    equal Array(expected), submitted
  end
end

test('Herdr creates selected uniform workspaces, repeats safely and attaches only outside Herdr') do
  herdr_fixture do |fixture, path|
    project = workspace_directory(fixture)
    context = { home: fixture[:home], picker: workspace_picker([project]), environment: {}, tty: false }
    2.times { equal 0, Herdr.run_workspaces_herdr(%w[start --ai claude], **context) }
    state = herdr_state(path)
    equal 1, state['workspaces'].length
    equal File.basename(project), state['workspaces'].first['label']
    equal %w[shell claude], state['workspaces'].first['tabs'].map { |tab| tab['label'] }
    equal [Archon::Workspaces::CLAUDE_COMMAND], state['workspaces'].first['tabs'].flat_map { |tab| tab['commands'] }
    equal project, state['workspaces'].first['cwd']
    equal 0, state['attachments']
    equal 1, state['calls'].count { |call| call == ['server'] }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context.merge(tty: true))
    equal 1, herdr_state(path)['attachments']
    equal herdr_state(path)['workspaces'].first['workspace_id'], herdr_state(path)['focused']
    equal 0, Herdr.run_workspaces_herdr(['start'], **context.merge(tty: true, environment: { 'HERDR_ENV' => '1' }))
    equal 1, herdr_state(path)['attachments']
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => [], 'remaining' => 1 } }
    # A failed attach is reported; its terminal output is discarded to keep test output clean.
    quiet = ->(command, arguments, **_) { Archon::Workspaces.run_command(command, arguments, stdio: :ignore) }
    equal 1, Herdr.run_workspaces_herdr(['start'], **context.merge(tty: true, run: quiet))
    equal 1, herdr_state(path)['attachments']
  end
end

test('Herdr uses exact folder labels and remembers distinct IDs for same-named projects') do
  herdr_fixture do |fixture, path|
    projects = %w[personal/one/a.b personal/two/a.b].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], picker: workspace_picker(projects), environment: {}, tty: false }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context)
    state = herdr_state(path)
    equal ['a.b', 'a.b'], state['workspaces'].map { |workspace| workspace['label'] }
    ids = state['workspaces'].map { |workspace| workspace['workspace_id'] }
    equal 2, ids.uniq.length
    selection_path = Archon::WorkspaceProjects.selection_path('herdr', home: fixture[:home], state_home: ENV['XDG_STATE_HOME'])
    equal projects.zip(ids).to_h, JSON.parse(File.read(selection_path))['workspace_ids']
    equal 0, Herdr.run_workspaces_herdr(['start'], **context.merge(picker: workspace_picker(projects.reverse), tty: true))
    equal ids.last, herdr_state(path)['focused']
    equal 0, Herdr.run_workspaces_herdr(['stop'], **context)
    equal 0, Herdr.run_workspaces_herdr(['start'], **context.merge(picker: workspace_picker(projects.reverse)))
    equal ids, herdr_state(path)['workspaces'].map { |workspace| workspace['workspace_id'] }
    equal projects.zip(ids).to_h, JSON.parse(File.read(selection_path))['workspace_ids']
    update_herdr_state(path) { |value| value['workspaces'].delete_at(0) }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context)
    state = herdr_state(path)
    equal 2, state['workspaces'].length
    equal ids.last, state['workspaces'].first['workspace_id']
    assert !ids.include?(state['workspaces'].last['workspace_id'])
  end
end

test('Herdr drops a stale remembered ID that a new workspace for another project reuses') do
  herdr_fixture do |fixture, path|
    created, stale = %w[cloned/created cloned/stale].map { |relative| workspace_directory(fixture, relative) }
    selection_path = Archon::WorkspaceProjects.selection_path('herdr', home: fixture[:home], state_home: ENV['XDG_STATE_HOME'])
    # A fresh session numbers workspaces from the start, so the first new workspace gets the stale ID.
    Archon::WorkspaceProjects.save_selection(selection_path, { 'projects' => [created, stale], 'workspace_ids' => { stale => 'w7' } })
    context = { home: fixture[:home], picker: workspace_picker([created, stale]), environment: {}, tty: false }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context)
    state = herdr_state(path)
    equal [created, stale], state['workspaces'].map { |workspace| workspace['cwd'] }
    equal %w[created stale], state['workspaces'].map { |workspace| workspace['label'] }
    ids = state['workspaces'].map { |workspace| workspace['workspace_id'] }
    equal({ created => ids.first, stale => ids.last }, JSON.parse(File.read(selection_path))['workspace_ids'])
  end
end

test('Herdr renames a remembered workspace to its folder and preserves manually created same-named workspaces') do
  herdr_fixture do |fixture, path|
    project = workspace_directory(fixture)
    seed_herdr_workspaces(path, ['renamed by hand', File.basename(project)])
    selection_path = Archon::WorkspaceProjects.selection_path('herdr', home: fixture[:home], state_home: ENV['XDG_STATE_HOME'])
    Archon::WorkspaceProjects.save_selection(selection_path, { 'projects' => [project], 'workspace_ids' => { project => 'w7' } })
    before = herdr_state(path)['workspaces'].map { |workspace| workspace['workspace_id'] }
    context = { home: fixture[:home], picker: workspace_picker([project]), environment: {}, tty: true }
    2.times { equal 0, Herdr.run_workspaces_herdr(['start'], **context) }
    state = herdr_state(path)
    equal before, state['workspaces'].map { |workspace| workspace['workspace_id'] }
    equal [File.basename(project)] * 2, state['workspaces'].map { |workspace| workspace['label'] }
    equal 'w7', state['focused']
    equal 1, state['calls'].count { |call| call.first(2) == %w[workspace rename] }
    assert state['calls'].none? { |call| call.first(2) == %w[workspace create] }
  end
end

test('Herdr picker cancellation, empty discovery and empty selections do not start a server') do
  herdr_fixture do |fixture, path|
    operation = ->(*_, **_) { raise 'must not operate on backend' }
    # Interactive and outside Herdr, so that an attempt to attach would show.
    context = { home: fixture[:home], start_server: operation, environment: {}, tty: true }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: operation)
    workspace_directory(fixture)
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: ->(*_, **_) { nil })
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker([]))
    # Start only asks whether the session runs.
    assert herdr_state(path)['calls'].all? { |call| call == %w[session list --json] }, herdr_state(path)['calls'].inspect
    equal 0, herdr_state(path)['attachments']
  end
end

test('Herdr pane run failures roll back newly created workspaces, continue, and allow retry') do
  herdr_fixture do |fixture, path|
    projects = %w[cloned/one cloned/two].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], picker: workspace_picker(projects), environment: {}, tty: false }
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => %w[pane run], 'remaining' => 1 } }
    equal 1, Herdr.run_workspaces_herdr(['start'], **context)
    equal [projects.last], herdr_state(path)['workspaces'].map { |workspace| workspace['cwd'] }
    assert herdr_state(path)['calls'].any? { |call| call.first(2) == %w[workspace close] }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context)
    equal projects.sort, herdr_state(path)['workspaces'].map { |workspace| workspace['cwd'] }.sort
  end
end

test('Herdr errors and malformed responses fail without creating resources') do
  fixture do |fixture|
    project = workspace_directory(fixture)
    ['', 'invalid JSON', '[]', '{"error":{"message":"denied"}}', '{"result":{}}'].each do |output|
      equal 1, Herdr.run_workspaces_herdr(['start'], home: fixture[:home], picker: workspace_picker([project]),
        capture: ->(*_) { { status: 0, output: output } }, start_server: ->(*) { raise 'must not start server' })
    end
    equal 1, Herdr.run_workspaces_herdr(['stop'], capture: ->(*_) { { status: 1, output: 'not found' } })
  end
end

test('failed Herdr server startup produces a private log and creates no workspaces') do
  herdr_fixture do |fixture, path|
    project = workspace_directory(fixture)
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => ['server'], 'remaining' => 1 } }
    state_home = File.join(fixture[:root], 'separate state')
    equal 1, Herdr.run_workspaces_herdr(['start'], home: fixture[:home], state_home: state_home, picker: workspace_picker([project]),
                                        environment: {}, tty: false)
    equal [], herdr_state(path)['workspaces']
    # The choice stays saved, so restart retries it.
    equal [project], Archon::WorkspaceProjects.load_selection(
      Archon::WorkspaceProjects.selection_path('herdr', home: fixture[:home], state_home: state_home))['projects']
    log = File.join(state_home, 'archon/workspaces-herdr-server.log')
    assert !File.exist?(File.join(ENV.fetch('XDG_STATE_HOME'), 'archon/workspaces-herdr-server.log'))
    assert File.read(log).include?('injected Herdr failure')
    equal 0o600, File.stat(log).mode & 0o777
  end
end

test('Herdr stop tolerates a stopped session and shuts down the entire dedicated session without project or state requirements') do
  herdr_fixture do |fixture, path|
    2.times { equal 0, run_archon(%w[w h stop])[:status] }
    assert herdr_state(path)['calls'].none? { |call| call.first(2) == %w[session stop] }
    seed_herdr_workspaces(path, %w[project extra ~])
    update_herdr_state(path) { |state| state['client_attached'] = true }
    2.times { equal 0, run_archon(%w[w h stop])[:status] }
    state = herdr_state(path)
    assert !state['running']
    equal 1, state['calls'].count { |call| call == %w[session stop archon --json] }
    assert state['calls'].none? { |call| call.first(2) == %w[workspace close] }
    assert !File.exist?(File.join(fixture[:home], 'projects'))
    assert !File.exist?(File.join(ENV['XDG_STATE_HOME'], 'archon/herdr.json'))
  end
end

test('Herdr detached stop preserves its target, logs failures, and allows retry') do
  herdr_fixture do |_, path|
    seed_herdr_workspaces(path, %w[one two extra])
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => %w[session stop], 'remaining' => 1 } }
    environment = { 'HERDR_ENV' => '1', 'HERDR_SESSION' => 'unrelated', 'HERDR_SOCKET_PATH' => '/unused/socket' }
    result = run_archon(%w[w h stop], environment)
    equal 1, result[:status]
    assert result[:stderr].include?('Workspace shutdown failed; see')
    assert herdr_state(path)['running']
    log = File.join(ENV['XDG_STATE_HOME'], 'archon/workspaces-herdr-stop.log')
    assert File.read(log).include?('Herdr session stop failed')
    equal 0o600, File.stat(log).mode & 0o777
    equal 0, run_archon(%w[w h stop], environment)[:status]
    assert !herdr_state(path)['running']
  end
end

test('Herdr validates shutdown options before delegating') do
  calls = []
  context = { environment: { 'HERDR_ENV' => '1' }, stop_detached: ->(arguments, _) { calls << arguments; 7 } }
  equal 7, Herdr.run_workspaces_herdr(['stop'], **context)
  equal 7, Herdr.run_workspaces_herdr(['kill'], **context)
  equal 7, Herdr.run_workspaces_herdr(%w[restart --ai codex], **context)
  [%w[stop -g current], %w[kill --ai codex], %w[stop extra], %w[restart extra], %w[restart --ai unknown]].each do |arguments|
    equal 2, Herdr.run_workspaces_herdr(arguments, **context)
  end
  equal [['stop'], ['kill'], %w[restart --ai codex]], calls
end

test('Herdr kill clears running and stopped sessions and default layouts, preserving configuration and projects') do
  herdr_fixture do |fixture, path|
    seed_herdr_workspaces(path, %w[project extra])
    project = workspace_directory(fixture)
    config = File.join(ENV.fetch('XDG_CONFIG_HOME'), 'herdr')
    FileUtils.mkdir_p(config)
    %w[session.json session-history.json config.toml plugins.json].each { |name| File.write(File.join(config, name), 'keep') }
    selection_path = Archon::WorkspaceProjects.selection_path('herdr', home: fixture[:home], state_home: ENV['XDG_STATE_HOME'])
    Archon::WorkspaceProjects.save_selection(selection_path, { 'projects' => [project], 'workspace_ids' => { project => 'w7' } })
    update_herdr_state(path) do |state|
      state['other_sessions'] = [{ 'name' => 'default', 'running' => true }, { 'name' => 'outside', 'running' => true }, { 'name' => 'idle', 'running' => false }]
    end
    2.times { equal 0, run_archon(%w[w h kill])[:status] }
    state = herdr_state(path)
    assert !state['running'] && state['other_sessions'].none? { |session| session['running'] }
    equal [], state['workspaces']
    equal ['default'], state['other_sessions'].map { |session| session['name'] }
    equal %w[archon outside idle], state['calls'].select { |call| call.first(2) == %w[session delete] }.map { |call| call[2] }
    equal %w[archon default outside], state['calls'].select { |call| call.first(2) == %w[session stop] }.map { |call| call[2] }
    %w[session.json session-history.json].each { |name| assert !File.exist?(File.join(config, name)) }
    %w[config.toml plugins.json].each { |name| equal 'keep', File.read(File.join(config, name)) }
    equal({ 'projects' => [project] }, JSON.parse(File.read(selection_path)))
    assert File.directory?(project)
    state['targets'].each do |target, arguments|
      equal arguments[2], target if [%w[session stop], %w[session delete]].include?(arguments.first(2))
    end
    Archon::WorkspaceProjects.save_selection(selection_path, { 'projects' => [project], 'workspace_ids' => { project => 'w7' } })
    equal 0, run_archon(%w[w h kill])[:status]
    equal({ 'projects' => [project] }, JSON.parse(File.read(selection_path)))
  end
end

test('Herdr kill continues after a session failure and its detached worker can retry') do
  herdr_fixture do |_, path|
    seed_herdr_workspaces(path, ['project'])
    update_herdr_state(path) do |state|
      state['failure'] = { 'prefix' => %w[session stop], 'remaining' => 1 }
      state['other_sessions'] = [{ 'name' => 'outside', 'running' => true }]
    end
    environment = { 'HERDR_ENV' => '1', 'HERDR_SESSION' => 'outside', 'HERDR_SOCKET_PATH' => '/unused/socket' }
    result = run_archon(%w[w h kill], environment)
    equal 1, result[:status]
    assert herdr_state(path)['running']
    equal [], herdr_state(path)['other_sessions']
    assert result[:stderr].include?('Workspace shutdown failed; see')
    equal 0, run_archon(%w[w h kill], environment)[:status]
    assert !herdr_state(path)['running']
  end
end

test('Herdr kill then start creates only newly selected projects and launches their tools') do
  herdr_fixture do |fixture, path|
    projects = %w[personal/one/same personal/two/same cloned/new cloned/old].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], environment: {}, tty: false }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker([*projects.first(2), projects.last]))
    equal 0, Herdr.run_workspaces_herdr(['kill'], **context)
    selected = [projects[2], projects[1], projects.first]
    2.times { equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker(selected)) }
    workspaces = herdr_state(path)['workspaces']
    equal selected, workspaces.map { |workspace| workspace['cwd'] }
    workspaces.each do |workspace|
      equal %w[shell claude], workspace['tabs'].map { |tab| tab['label'] }
      equal [Archon::Workspaces::CLAUDE_COMMAND], workspace['tabs'].flat_map { |tab| tab['commands'] }
    end
  end
end

test('Herdr kill reports layout cleanup and session deletion failures, continues and allows retry') do
  herdr_fixture do |_, path|
    seed_herdr_workspaces(path, ['project'])
    config = File.join(ENV.fetch('XDG_CONFIG_HOME'), 'herdr')
    layout = File.join(config, 'session.json')
    FileUtils.mkdir_p(layout)
    update_herdr_state(path) do |state|
      state['failure'] = { 'prefix' => %w[session delete], 'remaining' => 1 }
      state['other_sessions'] = [{ 'name' => 'default', 'running' => false }, { 'name' => 'outside', 'running' => true }]
    end
    result = run_archon(%w[w h kill])
    equal 1, result[:status]
    assert result[:stderr].include?('Herdr session delete failed')
    assert result[:stderr].include?('session.json')
    equal ['default'], herdr_state(path)['other_sessions'].map { |session| session['name'] }
    assert !herdr_state(path)['running']
    FileUtils.rmdir(layout)
    equal 0, run_archon(%w[w h kill])[:status]
    equal [], herdr_state(path)['workspaces']
  end
end

test('Herdr start waits for a shutting-down session to exit, then starts a new server') do
  herdr_fixture do |fixture, path|
    project = workspace_directory(fixture)
    context = { home: fixture[:home], picker: workspace_picker([project]), environment: {}, tty: false }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context)
    update_herdr_state(path) { |state| state['shutting_down'] = 4 }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context)
    state = herdr_state(path)
    assert state['running']
    equal 2, state['calls'].count { |call| call == ['server'] }
    equal 1, state['workspaces'].length
    raises(/still shutting down/) do
      Herdr.wait_for_shutdown(->(*_) { { status: 0, output: '{"sessions":[{"name":"archon","running":true}]}' } }, timeout: 0.1)
    end
  end
end

test('Herdr restart stops the session, waits for it to exit and restarts the saved selection without the checklist') do
  herdr_fixture do |fixture, path|
    projects = %w[cloned/one cloned/two].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], environment: {}, tty: false }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker(projects))
    ids = herdr_state(path)['workspaces'].map { |workspace| workspace['workspace_id'] }
    no_picker = ->(*_, **_) { raise 'restart must not show the checklist' }
    2.times { equal 0, Herdr.run_workspaces_herdr(%w[restart --ai codex], **context, picker: no_picker) }
    state = herdr_state(path)
    assert state['running']
    equal 2, state['calls'].count { |call| call == %w[session stop archon --json] }
    equal 3, state['calls'].count { |call| call == ['server'] }
    equal ids, state['workspaces'].map { |workspace| workspace['workspace_id'] }
    # A session already shutting down is waited for rather than stopped again.
    update_herdr_state(path) { |value| value['shutting_down'] = 3 }
    equal 0, Herdr.run_workspaces_herdr(['restart'], **context, picker: no_picker)
    equal 2, herdr_state(path)['calls'].count { |call| call == %w[session stop archon --json] }
    equal 4, herdr_state(path)['calls'].count { |call| call == ['server'] }
    equal 0, Herdr.run_workspaces_herdr(['restart'], **context.merge(tty: true), picker: no_picker)
    equal 1, herdr_state(path)['attachments']
  end
end

test('Herdr restart with no saved projects only stops the session') do
  herdr_fixture do |fixture, path|
    seed_herdr_workspaces(path, ['project'])
    status, output, = capture { Herdr.run_workspaces_herdr(['restart'], home: fixture[:home], environment: {}, tty: false) }
    equal 0, status
    assert output.include?('No projects selected.')
    assert !herdr_state(path)['running']
    assert herdr_state(path)['calls'].none? { |call| call == ['server'] }
  end
end

test('Herdr reattaches after a restart closes the attached client and records restart progress') do
  herdr_fixture do |fixture, path|
    project = workspace_directory(fixture)
    marker = File.join(ENV['XDG_STATE_HOME'], 'archon/workspaces-herdr-restart.json')
    attaches = 0
    run = lambda do |_, arguments, **_|
      equal %w[--session archon], arguments
      attaches += 1
      # Simulate a restart started from inside this client; it ends the client when it stops the server.
      Archon::Workspaces.mark_restart(marker, started_at: Time.now.to_f, finished: true) if attaches == 1
      attaches == 1 ? 1 : 0
    end
    context = { home: fixture[:home], picker: workspace_picker([project]), environment: {}, tty: true, run: run }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context)
    equal 2, attaches
    attaches = 5
    equal 0, Herdr.run_workspaces_herdr(['start'], **context)
    equal 6, attaches
    equal 0, Herdr.run_workspaces_herdr(['restart'], home: fixture[:home], environment: {}, tty: false)
    assert JSON.parse(File.read(marker))['finished']
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => %w[session stop], 'remaining' => 1 } }
    equal 1, Herdr.run_workspaces_herdr(['restart'], home: fixture[:home], environment: {}, tty: false)
    assert JSON.parse(File.read(marker))['finished']
  end
end

def herdr_sync_fixture
  herdr_fixture do |fixture, path|
    projects = %w[cloned/a cloned/b cloned/c].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], environment: {}, tty: false }
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker(projects.first(2)))
    update_herdr_state(path) do |state|
      state['next_id'] += 1
      state['workspaces'] << { 'workspace_id' => 'w999', 'label' => 'unmanaged', 'tabs' => [] }
    end
    selection_path = Archon::WorkspaceProjects.selection_path('herdr', home: fixture[:home], state_home: ENV['XDG_STATE_HOME'])
    yield fixture, path, projects, context, selection_path
  end
end

def herdr_labels(path)
  herdr_state(path)['workspaces'].map { |workspace| workspace['label'] }
end

test('Herdr start pre-checks open projects, opens and closes after confirmation, and saves the open set') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    a, b, c = projects
    saved = Archon::WorkspaceProjects.load_selection(selection_path)
    Archon::WorkspaceProjects.save_selection(selection_path, saved.merge('projects' => [a]))
    shown = []
    asked = []
    calls_before = herdr_state(path)['calls'].length
    equal 0, Herdr.run_workspaces_herdr(%w[start --ai codex], **context, picker: recording_picker([b, c], shown),
                                        confirm: ->(labels) { asked << labels; true })
    equal [[a, b]], shown
    equal [['cloned/a']], asked
    state = herdr_state(path)
    equal %w[b unmanaged c], herdr_labels(path)
    equal %w[shell codex], state['workspaces'].last['tabs'].map { |tab| tab['label'] }
    calls = state['calls'].drop(calls_before)
    assert calls.none? { |call| call.first(2) == %w[workspace focus] || call == ['server'] || call.empty? }, 'start changed the view'
    equal 0, state['attachments']
    saved = Archon::WorkspaceProjects.load_selection(selection_path)
    equal [b, c], saved['projects']
    equal [b, c], saved['workspace_ids'].keys
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([b, c], shown), confirm: no_confirmation)
    equal [b, c], shown.last
    equal %w[b unmanaged c], herdr_labels(path)
  end
end

test('Herdr start opens without confirmation and closing everything saves an empty selection') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker(projects, []), confirm: no_confirmation)
    equal %w[a b unmanaged c], herdr_labels(path)
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([], []), confirm: ->(_) { true })
    equal ['unmanaged'], herdr_labels(path)
    saved = Archon::WorkspaceProjects.load_selection(selection_path)
    equal [], saved['projects']
    equal({}, saved['workspace_ids'])
  end
end

test('Herdr start declined confirmation and cancellation change nothing') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    saved = File.read(selection_path)
    before = herdr_state(path)['workspaces']
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([projects[2]], []), confirm: ->(_) { false })
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker(nil, []), confirm: no_confirmation)
    equal before, herdr_state(path)['workspaces']
    equal saved, File.read(selection_path)
  end
end

test('Herdr start pre-checks the saved selection and launches the server when no session is running') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    a, b, c = projects
    update_herdr_state(path) { |state| state['running'] = false }
    shown = []
    asked = []
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([a, c], shown),
                                        confirm: ->(labels) { asked << labels; true })
    equal [[a, b]], shown
    assert herdr_state(path)['calls'].include?(['server']), 'server was not launched'
    # The restarted server restores the saved workspaces, so the unchecked one closes after confirmation.
    equal [['cloned/b']], asked
    equal %w[a unmanaged c], herdr_labels(path)
    equal [a, c], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

test('Herdr start pre-checks the saved selection while the session runs without managed workspaces') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    a, b, = projects
    update_herdr_state(path) { |state| state['workspaces'].select! { |workspace| workspace['label'] == 'unmanaged' } }
    calls_before = herdr_state(path)['calls'].length
    shown = []
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([a], shown), confirm: no_confirmation)
    equal [[a, b]], shown
    equal %w[unmanaged a], herdr_labels(path)
    assert !herdr_state(path)['calls'].drop(calls_before).include?(['server']), 'start launched a second server'
    equal [a], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
  end
end

test('Herdr start that launches the session stops it again when closing its restored workspaces is declined') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    a, _, c = projects
    FileUtils.rm_rf(a)
    update_herdr_state(path) { |state| state['running'] = false }
    saved = File.read(selection_path)
    calls_before = herdr_state(path)['calls'].length
    asked = []
    status, output, = capture do
      Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([c], []), confirm: ->(labels) { asked << labels; false })
    end
    equal 0, status
    # A restored workspace whose folder is gone is marked as in the checklist.
    equal [['cloned/a (missing)', 'cloned/b']], asked
    assert output.include?('Stopped the session that this start launched'), output
    state = herdr_state(path)
    equal false, state['running']
    equal %w[a b unmanaged], herdr_labels(path)
    calls = state['calls'].drop(calls_before)
    assert calls.include?(['server']), 'start did not launch the session'
    assert calls.none? { |call| call.first(2) == %w[workspace create] }, 'start opened a project'
    equal saved, File.read(selection_path)
  end
end

test('Herdr start keeps the selection when stopping a just-launched session fails, and keeps a restored project whose close fails') do
  herdr_sync_fixture do |fixture, path, projects, context, selection_path|
    a, b, c = projects
    FileUtils.rm_rf(a)
    update_herdr_state(path) { |state| state['running'] = false }
    saved = File.read(selection_path)
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => %w[session stop], 'remaining' => 1 } }
    status, = capture do
      Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([c], []), confirm: ->(_) { false })
    end
    equal 1, status
    equal saved, File.read(selection_path)
    Herdr.run_workspaces_herdr(['stop'], home: fixture[:home])
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => %w[workspace close], 'remaining' => 1 } }
    status, = capture do
      Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([c], []), confirm: ->(_) { true })
    end
    equal 1, status
    # The restored workspace of the missing folder failed to close and stays open, so it stays saved.
    equal %w[a unmanaged c], herdr_labels(path)
    equal [a, c], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
    assert !herdr_labels(path).include?(File.basename(b))
  end
end

test('Herdr start reports a failed close, keeps that project open and continues') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => %w[workspace close], 'remaining' => 1 } }
    status, = capture do
      Herdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([], []), confirm: ->(_) { true })
    end
    equal 1, status
    equal %w[a unmanaged], herdr_labels(path)
    saved = Archon::WorkspaceProjects.load_selection(selection_path)
    equal [projects[0]], saved['projects']
    equal [projects[0]], saved['workspace_ids'].keys
  end
end

test('Herdr start requires an interactive terminal and rejects invalid options') do
  herdr_sync_fixture do |_, path, _, context, _|
    status, _, error = capture { Herdr.run_workspaces_herdr(['start'], **context, confirm: no_confirmation) }
    equal 1, status
    assert error.include?('interactive terminal'), error
    equal 2, Herdr.run_workspaces_herdr(%w[start --ai unknown], **context, picker: ->(*_, **_) { raise 'no' })
    equal %w[a b unmanaged], herdr_labels(path)
  end
end

def herdr_inside_workspace(context, workspace_id)
  context.merge(environment: { 'HERDR_ENV' => '1', 'HERDR_WORKSPACE_ID' => workspace_id })
end

test('Herdr start run from a workspace it closes saves the result before closing that workspace last') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    ids = Archon::WorkspaceProjects.load_selection(selection_path)['workspace_ids']
    real = Archon::Workspaces.method(:capture_command)
    closes = []
    capture_command = lambda do |command, arguments|
      if arguments[2, 2] == %w[workspace close]
        saved = Archon::WorkspaceProjects.load_selection(selection_path)
        closes << [arguments.last, saved['projects'], saved['workspace_ids']]
      end
      real.call(command, arguments)
    end
    _, output, = capture do
      equal 0, Herdr.run_workspaces_herdr(['start'], **herdr_inside_workspace(context, ids.fetch(projects[0])), capture: capture_command,
                                          picker: recording_picker([], []), confirm: ->(_) { true })
    end
    equal [ids.fetch(projects[1]), ids.fetch(projects[0])], closes.map(&:first)
    equal [[], {}], closes.last.drop(1)
    assert output.include?('Closing cloned/a last, because this command may run in it.'), output
    equal ['unmanaged'], herdr_labels(path)
  end
end

test('Herdr start keeps the calling workspace saved when closing it fails') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    ids = Archon::WorkspaceProjects.load_selection(selection_path)['workspace_ids']
    real = Archon::Workspaces.method(:capture_command)
    capture_command = lambda do |command, arguments|
      next { status: 1, output: 'close refused' } if arguments.drop(2) == ['workspace', 'close', ids.fetch(projects[0])]
      real.call(command, arguments)
    end
    status, = capture do
      Herdr.run_workspaces_herdr(['start'], **herdr_inside_workspace(context, ids.fetch(projects[0])), capture: capture_command,
                                 picker: recording_picker([], []), confirm: ->(_) { true })
    end
    equal 1, status
    equal %w[a unmanaged], herdr_labels(path)
    saved = Archon::WorkspaceProjects.load_selection(selection_path)
    equal [projects[0]], saved['projects']
    equal({ projects[0] => ids.fetch(projects[0]) }, saved['workspace_ids'])
  end
end

test('Herdr start lists an open project whose folder is gone as missing, keeps it while checked and closes it when unchecked') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    a, b, c = projects
    FileUtils.rm_rf([a, c])
    shown = []
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: listing_picker([a, b], shown), confirm: no_confirmation)
    equal [{ projects: [a, b], missing: [a], checked: [a, b] }], shown
    equal %w[a b unmanaged], herdr_labels(path)
    equal [a, b], Archon::WorkspaceProjects.load_selection(selection_path)['projects']
    asked = []
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: listing_picker([b], shown), confirm: ->(labels) { asked << labels; true })
    equal [['cloned/a (missing)']], asked
    equal %w[b unmanaged], herdr_labels(path)
    saved = Archon::WorkspaceProjects.load_selection(selection_path)
    equal [b], saved['projects']
    equal [b], saved['workspace_ids'].keys
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: listing_picker([b], shown), confirm: no_confirmation)
    equal({ projects: [b], missing: [], checked: [b] }, shown.last)
  end
end

test('Herdr start reports a failure to prepare new workspaces, still closes, and keeps the failed project saved') do
  herdr_sync_fixture do |_, path, projects, context, selection_path|
    _, b, c = projects
    confirmed = false
    failed = false
    real = Archon::Workspaces.method(:capture_command)
    capture_command = lambda do |command, arguments|
      if confirmed && !failed && arguments.drop(2) == %w[workspace list]
        failed = true
        next { status: 1, output: 'list refused' }
      end
      real.call(command, arguments)
    end
    status, _, error = capture do
      Herdr.run_workspaces_herdr(['start'], **context, capture: capture_command, picker: recording_picker([b, c], []),
                                 confirm: ->(_) { confirmed = true })
    end
    equal 1, status
    assert error.include?('list refused'), error
    equal %w[b unmanaged], herdr_labels(path)
    saved = Archon::WorkspaceProjects.load_selection(selection_path)
    equal [b, c], saved['projects']
    equal [b], saved['workspace_ids'].keys
  end
end

test('Herdr start ignores a remembered ID of a deleted folder that another workspace now uses') do
  herdr_sync_fixture do |_, path, projects, context, _|
    a, b, c = projects
    FileUtils.rm_rf(a)
    update_herdr_state(path) do |state|
      state['workspaces'].find { |workspace| workspace['label'] == 'a' }['label'] = 'notes'
    end
    shown = []
    equal 0, Herdr.run_workspaces_herdr(['start'], **context, picker: listing_picker([b], shown), confirm: no_confirmation)
    equal [{ projects: [b, c], missing: [], checked: [b] }], shown
    equal %w[notes b unmanaged], herdr_labels(path)
  end
end

test('Herdr start attaches after syncing outside Herdr, to the first checked project, and not after a failure') do
  herdr_sync_fixture do |_, path, projects, context, _|
    _, b, c = projects
    equal 0, Herdr.run_workspaces_herdr(['start'], **context.merge(tty: true), picker: recording_picker([c, b], []), confirm: ->(_) { true })
    equal 1, herdr_state(path)['attachments']
    focused = herdr_state(path)['workspaces'].find { |workspace| workspace['workspace_id'] == herdr_state(path)['focused'] }
    equal 'c', focused['label']
    equal %w[b unmanaged c], herdr_labels(path)
    # A second identical run changes nothing and still attaches.
    equal 0, Herdr.run_workspaces_herdr(['start'], **context.merge(tty: true), picker: recording_picker([c, b], []), confirm: no_confirmation)
    equal %w[b unmanaged c], herdr_labels(path)
    equal 2, herdr_state(path)['attachments']
    update_herdr_state(path) { |state| state['failure'] = { 'prefix' => %w[workspace close], 'remaining' => 1 } }
    status, = capture { Herdr.run_workspaces_herdr(['start'], **context.merge(tty: true), picker: recording_picker([c], []), confirm: ->(_) { true }) }
    equal 1, status
    equal 2, herdr_state(path)['attachments']
  end
end
