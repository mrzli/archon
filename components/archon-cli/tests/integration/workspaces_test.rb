require_relative '../workspace_helpers'

test('real tmux project layouts are tagged, repeat safely, and stop preserves unrelated sessions') do
  fixture do |fixture|
    socket = File.join(fixture[:root], 'tmux.sock')
    invoke = lambda do |arguments|
      Archon::Shared.run_process('/usr/bin/tmux', ['-S', socket, '-f', '/dev/null', *arguments])
    end
    run = lambda do |_, arguments, **_|
      arguments = arguments.dup
      arguments[3] = 'sleep 60' if arguments.first == 'send-keys'
      invoke.call(arguments)[:status] || 1
    end
    capture = lambda do |_, arguments|
      result = invoke.call(arguments)
      { status: result[:status] || 1, output: "#{result[:stdout]}#{result[:stderr]}".rstrip }
    end
    projects = ['cloned/a.b', 'personal/owner/plain project'].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], environment: {}, tty: false, run: run, capture: capture, picker: workspace_picker(projects) }
    begin
      2.times { equal 0, Archon::WorkspacesTmux.run_workspaces_tmux(['start'], **context) }
      definitions = Archon::WorkspacesTmux.project_definitions(projects)
      equal ['a-b', 'plain project'], definitions.map { |definition| definition[:session] }
      definitions.each do |definition|
        result = invoke.call(['list-windows', '-t', "=#{definition[:session]}", '-F', '#{window_name}'])
        equal 0, result[:status]
        equal %w[shell claude], result[:stdout].lines.map(&:strip)
        result = invoke.call(['show-options', '-qv', '-t', "=#{definition[:session]}:", '@archon-managed'])
        equal 0, result[:status]
        equal '1', result[:stdout].strip
      end
      equal 0, invoke.call(['new-session', '-d', '-s', 'archon-unmanaged', 'sleep', '60'])[:status]
      FileUtils.rm_rf(File.join(fixture[:home], 'projects'))
      2.times { equal 0, Archon::WorkspacesTmux.run_workspaces_tmux(['stop'], **context) }
      equal "archon-unmanaged\n", invoke.call(['list-sessions', '-F', '#S'])[:stdout]
      equal 0, invoke.call(['kill-session', '-t', '=archon-unmanaged'])[:status]
      equal 0, Archon::WorkspacesTmux.run_workspaces_tmux(['stop'], **context)
    ensure
      invoke.call(['kill-server'])
    end
  end
end

test('real tmux restart from inside a session reattaches the terminal that started the workspaces') do
  fixture do |fixture|
    socket_dir = File.join(fixture[:root], 'tmux')
    FileUtils.mkdir_p(socket_dir, mode: 0o700)
    write_executable(File.join(fixture[:bin], 'tmux'), "#!/bin/sh\nexec /usr/bin/tmux -f /dev/null \"$@\"\n")
    write_executable(File.join(fixture[:bin], 'claude'), "#!/bin/sh\nexec sleep 60\n")
    workspace_directory(fixture, 'cloned/project')
    environment = { 'TMUX_TMPDIR' => socket_dir }
    tmux = ->(*arguments) { Open3.capture3(environment, File.join(fixture[:bin], 'tmux'), *arguments).first.strip }
    marker = File.join(ENV.fetch('XDG_STATE_HOME'), 'archon/workspaces-tmux-restart.json')
    begin
      workspace_terminal(%w[w t start], environment: environment) do |terminal, wait, _|
        wait.call('Choose projects')
        terminal.write(" \r")
        Timeout.timeout(10) { sleep 0.05 until tmux.call('list-clients', '-F', '#S') == 'project' }
        tmux.call('set-option', '-t', '=project:', '@before-restart', '1')
        tmux.call('send-keys', '-t', '=project:shell', "#{RbConfig.ruby} #{ARCHON} w t restart", 'Enter')
        Timeout.timeout(30) do
          sleep 0.05 until File.exist?(marker) && JSON.parse(File.read(marker))['finished'] &&
                           tmux.call('list-clients', '-F', '#S') == 'project'
        end
        equal '', tmux.call('show-options', '-qv', '-t', '=project:', '@before-restart')
        tmux.call('kill-server')
      end
    ensure
      tmux.call('kill-server')
    end
  end
end

test('real tmux start closes only the unchecked session and leaves other and unmanaged sessions open') do
  fixture do |fixture|
    socket = File.join(fixture[:root], 'tmux.sock')
    invoke = lambda do |arguments|
      Archon::Shared.run_process('/usr/bin/tmux', ['-S', socket, '-f', '/dev/null', *arguments])
    end
    run = lambda do |_, arguments, **_|
      arguments = arguments.dup
      arguments[3] = 'sleep 60' if arguments.first == 'send-keys'
      invoke.call(arguments)[:status] || 1
    end
    capture = lambda do |_, arguments|
      result = invoke.call(arguments)
      { status: result[:status] || 1, output: "#{result[:stdout]}#{result[:stderr]}".rstrip }
    end
    projects = %w[cloned/one cloned/two].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], environment: {}, tty: false, run: run, capture: capture }
    sessions = -> { invoke.call(['list-sessions', '-F', '#S'])[:stdout].lines.map(&:strip).sort }
    begin
      equal 0, Archon::WorkspacesTmux.run_workspaces_tmux(['start'], **context, picker: workspace_picker(projects))
      equal 0, invoke.call(['new-session', '-d', '-s', 'unmanaged', 'sleep', '60'])[:status]
      shown = []
      equal 0, Archon::WorkspacesTmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([projects.last], shown),
                                                          confirm: ->(_) { true })
      equal [projects], shown
      equal %w[two unmanaged], sessions.call
      equal [projects.last], JSON.parse(File.read(File.join(ENV.fetch('XDG_STATE_HOME'), 'archon/workspaces/tmux.json')))['projects']
      equal 0, Archon::WorkspacesTmux.run_workspaces_tmux(['start'], **context, picker: recording_picker([], []), confirm: ->(_) { true })
      equal %w[unmanaged], sessions.call
    ensure
      invoke.call(['kill-server'])
    end
  end
end

test('real tmux start run from a session it closes saves the result and closes that session last') do
  fixture do |fixture|
    socket_dir = File.join(fixture[:root], 'tmux')
    FileUtils.mkdir_p(socket_dir, mode: 0o700)
    write_executable(File.join(fixture[:bin], 'tmux'), "#!/bin/sh\nexec /usr/bin/tmux -f /dev/null \"$@\"\n")
    write_executable(File.join(fixture[:bin], 'claude'), "#!/bin/sh\nexec sleep 60\n")
    %w[cloned/one cloned/two].each { |relative| workspace_directory(fixture, relative) }
    environment = { 'TMUX_TMPDIR' => socket_dir }
    tmux = ->(*arguments) { Open3.capture3(environment, File.join(fixture[:bin], 'tmux'), *arguments).first.strip }
    wait_for_pane = lambda do |text|
      Timeout.timeout(10) { sleep 0.05 until tmux.call('capture-pane', '-p', '-t', '=one:shell').include?(text) }
    end
    selection_path = File.join(ENV.fetch('XDG_STATE_HOME'), 'archon/workspaces/tmux.json')
    begin
      workspace_terminal(%w[w t start], environment: environment) do |terminal, wait, _|
        wait.call('Choose projects')
        terminal.write(" j \r")
        Timeout.timeout(10) { sleep 0.05 until tmux.call('list-clients', '-F', '#S') == 'one' }
        tmux.call('send-keys', '-t', '=one:shell', "#{RbConfig.ruby} #{ARCHON} w t start", 'Enter')
        wait_for_pane.call('Choose projects')
        tmux.call('send-keys', '-t', '=one:shell', 'Space', 'j', 'Space', 'Enter')
        wait_for_pane.call('[y/N]')
        tmux.call('send-keys', '-t', '=one:shell', 'y', 'Enter')
        Timeout.timeout(10) { sleep 0.05 until tmux.call('list-sessions', '-F', '#S').empty? }
      end
      equal [], JSON.parse(File.read(selection_path))['projects']
    ensure
      tmux.call('kill-server')
    end
  end
end
