require_relative '../workspace_helpers'

test('real Herdr start revives stopped tools and kill clears saved sessions before a new selection') do
  fixture do |fixture|
    File.symlink('/usr/bin/herdr', File.join(fixture[:bin], 'herdr'))
    ENV['XDG_RUNTIME_DIR'] = File.join(fixture[:root], 'runtime')
    FileUtils.mkdir_p(ENV['XDG_RUNTIME_DIR'])
    config = File.join(ENV.fetch('XDG_CONFIG_HOME'), 'herdr')
    FileUtils.mkdir_p(config)
    File.write(File.join(config, 'config.toml'), "onboarding = false\n[terminal]\ndefault_shell = '/bin/bash'\n")
    write_executable(File.join(fixture[:bin], 'claude'), <<~'SH')
      #!/bin/sh
      printf '%s\n' "$0 $*" >> tool-starts
      exec sleep 60
    SH
    projects = %w[cloned/old cloned/new].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], environment: {}, tty: false }
    invoke = ->(session, arguments) { Archon::Herdr.request(session, arguments, Archon::Workspaces.method(:capture_command)) }
    wait_for_tools = lambda do |project, count = 1|
      Timeout.timeout(10) do
        path = File.join(project, 'tool-starts')
        sleep 0.05 until File.exist?(path) && File.readlines(path).length == count
        assert File.read(path).match?(%r{/claude $})
      end
    end
    begin
      status, _, error = capture { Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker([projects.first])) }
      assert status == 0, "#{error}\n#{File.read(File.join(ENV.fetch('XDG_STATE_HOME'), 'archon/workspaces-herdr-server.log'))}"
      wait_for_tools.call(projects.first)
      before = invoke.call('archon', %w[workspace list]).fetch('workspaces').map { |item| item['workspace_id'] }
      focused = invoke.call('archon', ['tab', 'list', '--workspace', before.first]).fetch('tabs').select { |tab| tab['focused'] }
      equal ['shell'], focused.map { |tab| tab['label'] }
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['stop'], **context)
      inside = context.merge(environment: { 'HERDR_ENV' => '1' }, picker: workspace_picker([projects.first]))
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **inside)
      wait_for_tools.call(projects.first, 2)
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **inside)
      equal before, invoke.call('archon', %w[workspace list]).fetch('workspaces').map { |item| item['workspace_id'] }
      # The saved ID finds a workspace renamed by hand and restores its folder label.
      invoke.call('archon', ['workspace', 'rename', before.first, 'renamed by hand'])
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **inside)
      equal ['old'], invoke.call('archon', %w[workspace list]).fetch('workspaces').map { |item| item['label'] }
      tabs = invoke.call('archon', ['tab', 'list', '--workspace', before.first]).fetch('tabs')
      panes = invoke.call('archon', ['pane', 'list', '--workspace', before.first]).fetch('panes')
      process_info = lambda do |label|
        tab = tabs.find { |item| item['label'] == label }
        pane = panes.find { |item| item['tab_id'] == tab['tab_id'] }
        invoke.call('archon', ['pane', 'process-info', '--pane', pane['pane_id']]).fetch('process_info')
      end
      Timeout.timeout(10) { sleep 0.05 until Archon::Herdr.idle_shell?(process_info.call('shell')) }
      assert !Archon::Herdr.idle_shell?(process_info.call('claude'))
      %w[default outside].each do |session|
        output = File.open(File.join(fixture[:root], "#{session}.log"), 'a')
        pid = Process.spawn('/usr/bin/herdr', '--session', session, 'server', in: File::NULL, out: output, err: output)
        Process.detach(pid)
        output.close
        Timeout.timeout(10) do
          sleep 0.05 until invoke.call('archon', %w[session list --json]).fetch('sessions').any? { |item| item['name'] == session && item['running'] }
        end
        invoke.call(session, ['workspace', 'create', '--cwd', projects.first, '--label', 'extra', '--no-focus'])
        invoke.call(session, ['session', 'stop', session, '--json'])
      end
      2.times { equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['kill'], **context) }
      sessions = invoke.call('archon', %w[session list --json]).fetch('sessions')
      equal ['default'], sessions.map { |item| item['name'] }
      assert !sessions.first['running']
      assert !File.exist?(File.join(config, 'session.json'))
      assert File.exist?(File.join(config, 'config.toml'))
      2.times { equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker([projects.last])) }
      wait_for_tools.call(projects.last)
      workspaces = invoke.call('archon', %w[workspace list]).fetch('workspaces')
      equal ['new'], workspaces.map { |workspace| workspace['label'] }
      equal 2, File.readlines(File.join(projects.first, 'tool-starts')).length
    ensure
      %w[archon default outside].each do |session|
        Archon::Workspaces.capture_command('herdr', ['--session', session, 'session', 'stop', session, '--json'])
      end
    end
  end
end

test('real Herdr start waits for a shutting-down session and restart brings the saved selection back') do
  fixture do |fixture|
    File.symlink('/usr/bin/herdr', File.join(fixture[:bin], 'herdr'))
    ENV['XDG_RUNTIME_DIR'] = File.join(fixture[:root], 'runtime')
    FileUtils.mkdir_p(ENV['XDG_RUNTIME_DIR'])
    config = File.join(ENV.fetch('XDG_CONFIG_HOME'), 'herdr')
    FileUtils.mkdir_p(config)
    File.write(File.join(config, 'config.toml'), "onboarding = false\n[terminal]\ndefault_shell = '/bin/bash'\n")
    # Tools that ignore hangups keep the server shutting down long enough to observe.
    write_executable(File.join(fixture[:bin], 'claude'), "#!/bin/sh\ntrap '' HUP TERM\nexec sleep 60\n")
    project = workspace_directory(fixture, 'cloned/project')
    context = { home: fixture[:home], environment: {}, tty: false }
    capture = Archon::Workspaces.method(:capture_command)
    begin
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker([project]))
      sleep 0.5
      stopper = Process.spawn('herdr', '--session', 'archon', 'session', 'stop', 'archon', '--json', out: File::NULL, err: File::NULL)
      Timeout.timeout(5) { sleep 0.01 until Archon::WorkspacesHerdr.shutting_down?(capture) }
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker([project]))
      Process.wait(stopper)
      equal ['project'], Archon::Herdr.request('archon', %w[workspace list], capture).fetch('workspaces').map { |item| item['label'] }
      no_picker = ->(*_, **_) { raise 'restart must not show the checklist' }
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['restart'], **context, picker: no_picker)
      assert Archon::WorkspacesHerdr.session_running?(capture)
      equal ['project'], Archon::Herdr.request('archon', %w[workspace list], capture).fetch('workspaces').map { |item| item['label'] }
    ensure
      capture.call('herdr', ['--session', 'archon', 'session', 'stop', 'archon', '--json'])
    end
  end
end

test('real Herdr restart from inside a pane reattaches the terminal that started the workspaces') do
  fixture do |fixture|
    File.symlink('/usr/bin/herdr', File.join(fixture[:bin], 'herdr'))
    ENV['XDG_RUNTIME_DIR'] = File.join(fixture[:root], 'runtime')
    FileUtils.mkdir_p(ENV['XDG_RUNTIME_DIR'])
    config = File.join(ENV.fetch('XDG_CONFIG_HOME'), 'herdr')
    FileUtils.mkdir_p(config)
    File.write(File.join(config, 'config.toml'), "onboarding = false\n[terminal]\ndefault_shell = '/bin/bash'\n")
    write_executable(File.join(fixture[:bin], 'claude'), "#!/bin/sh\nexec sleep 60\n")
    workspace_directory(fixture, 'cloned/project')
    capture = Archon::Workspaces.method(:capture_command)
    server_log = File.join(config, 'sessions/archon/herdr-server.log')
    clients = -> { File.exist?(server_log) ? File.read(server_log).scan('client connected').length : 0 }
    marker = File.join(ENV.fetch('XDG_STATE_HOME'), 'archon/workspaces-herdr-restart.json')
    begin
      workspace_terminal(%w[w h start]) do |terminal, wait, _|
        wait.call('Choose projects')
        terminal.write(" \r")
        Timeout.timeout(10) { sleep 0.05 until clients.call == 1 }
        workspace = Archon::Herdr.request('archon', %w[workspace list], capture).fetch('workspaces').first
        tabs = Archon::Herdr.request('archon', ['tab', 'list', '--workspace', workspace['workspace_id']], capture).fetch('tabs')
        panes = Archon::Herdr.request('archon', ['pane', 'list', '--workspace', workspace['workspace_id']], capture).fetch('panes')
        shell = panes.find { |pane| pane['tab_id'] == tabs.find { |tab| tab['label'] == 'shell' }['tab_id'] }
        Archon::Herdr.request('archon', ['pane', 'run', shell['pane_id'], "#{RbConfig.ruby} #{ARCHON} w h restart"], capture)
        Timeout.timeout(30) do
          sleep 0.05 until File.exist?(marker) && JSON.parse(File.read(marker))['finished'] && clients.call == 2
        end
        assert Archon::WorkspacesHerdr.session_running?(capture)
        capture.call('herdr', ['--session', 'archon', 'session', 'stop', 'archon', '--json'])
      end
      # Stopping the session at the end closes the reattached client without another reattach.
      equal 2, clients.call
    ensure
      capture.call('herdr', ['--session', 'archon', 'session', 'stop', 'archon', '--json'])
    end
  end
end

test('real Herdr start closes only the unchecked workspace and leaves other and unmanaged workspaces open') do
  fixture do |fixture|
    File.symlink('/usr/bin/herdr', File.join(fixture[:bin], 'herdr'))
    ENV['XDG_RUNTIME_DIR'] = File.join(fixture[:root], 'runtime')
    FileUtils.mkdir_p(ENV['XDG_RUNTIME_DIR'])
    config = File.join(ENV.fetch('XDG_CONFIG_HOME'), 'herdr')
    FileUtils.mkdir_p(config)
    File.write(File.join(config, 'config.toml'), "onboarding = false\n[terminal]\ndefault_shell = '/bin/bash'\n")
    write_executable(File.join(fixture[:bin], 'claude'), "#!/bin/sh\nexec sleep 60\n")
    projects = %w[cloned/one cloned/two].map { |relative| workspace_directory(fixture, relative) }
    context = { home: fixture[:home], environment: {}, tty: false }
    capture = Archon::Workspaces.method(:capture_command)
    labels = -> { Archon::Herdr.request('archon', %w[workspace list], capture).fetch('workspaces').map { |item| item['label'] } }
    begin
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **context, picker: workspace_picker(projects))
      Archon::Herdr.request('archon', ['workspace', 'create', '--cwd', projects.first, '--label', 'unmanaged', '--no-focus'], capture)
      shown = []
      equal 0, Archon::WorkspacesHerdr.run_workspaces_herdr(['start'], **context, picker: recording_picker([projects.last], shown),
                                                            confirm: ->(_) { true })
      equal [projects], shown
      equal %w[two unmanaged], labels.call
      selection_path = File.join(ENV.fetch('XDG_STATE_HOME'), 'archon/workspaces/herdr.json')
      saved = JSON.parse(File.read(selection_path))
      equal [projects.last], saved['projects']
      equal [projects.last], saved['workspace_ids'].keys
    ensure
      capture.call('herdr', ['--session', 'archon', 'session', 'stop', 'archon', '--json'])
    end
  end
end

test('real Herdr panes do not keep the SSH login that started the server or opened them') do
  fixture do |fixture|
    # Herdr gives its panes an agent socket of its own, so what the server was given is recorded here.
    server_environment = File.join(fixture[:root], 'server-environment')
    write_executable(File.join(fixture[:bin], 'herdr'), <<~SH)
      #!/bin/sh
      [ "$3" = server ] && env -0 > '#{server_environment}'
      exec /usr/bin/herdr "$@"
    SH
    ENV['XDG_RUNTIME_DIR'] = File.join(fixture[:root], 'runtime')
    FileUtils.mkdir_p(ENV['XDG_RUNTIME_DIR'])
    config = File.join(ENV.fetch('XDG_CONFIG_HOME'), 'herdr')
    FileUtils.mkdir_p(config)
    File.write(File.join(config, 'config.toml'), <<~TOML)
      onboarding = false
      [terminal]
      default_shell = '/bin/bash'
      [keys]
      new_tab = 'alt+n'
      [ui]
      prompt_new_tab_name = false
    TOML
    write_executable(File.join(fixture[:bin], 'claude'), "#!/bin/sh\nexec sleep 60\n")
    workspace_directory(fixture, 'cloned/project')
    capture = Archon::Workspaces.method(:capture_command)
    invoke = ->(arguments) { Archon::Herdr.request('archon', arguments, capture) }
    login = { 'SSH_CONNECTION' => '192.0.2.1 50000 192.0.2.2 22', 'SSH_CLIENT' => '192.0.2.1 50000 22', 'SSH_TTY' => '/dev/pts/99' }
    agent = { 'SSH_AUTH_SOCK' => File.join(fixture[:root], 'agent.sock') }
    read_environment = ->(path) { File.read(path).split("\0").to_h { |entry| entry.split('=', 2) } }
    pane_environment = lambda do |pane|
      path = File.join(fixture[:root], "environment-#{pane['tab_id'].gsub(/\W/, '-')}")
      invoke.call(['pane', 'run', pane['pane_id'], "env -0 > '#{path}.part' && mv '#{path}.part' '#{path}'"])
      Timeout.timeout(10) { sleep 0.05 until File.exist?(path) }
      read_environment.call(path)
    end
    begin
      workspace_terminal(%w[w h start], environment: login.merge(agent)) do |terminal, wait, _|
        wait.call('Choose projects')
        terminal.write(" \r")
        server_log = File.join(config, 'sessions/archon/herdr-server.log')
        Timeout.timeout(10) { sleep 0.05 until File.exist?(server_log) && File.read(server_log).include?('client connected') }
        workspace = invoke.call(%w[workspace list]).fetch('workspaces').first['workspace_id']
        list = ->(kind) { invoke.call([kind, 'list', '--workspace', workspace]).fetch("#{kind}s") }
        tabs = list.call('tab')
        shell = tabs.find { |tab| tab['label'] == 'shell' }['tab_id']
        terminal.write("\en")
        Timeout.timeout(10) { sleep 0.05 until list.call('tab').length == tabs.length + 1 }
        opened = (list.call('tab').map { |tab| tab['tab_id'] } - tabs.map { |tab| tab['tab_id'] }).first
        [shell, opened].each do |tab|
          equal({}, pane_environment.call(list.call('pane').find { |pane| pane['tab_id'] == tab }).slice(*login.keys))
        end
        equal agent, read_environment.call(server_environment).slice(*login.keys, *agent.keys)
        capture.call('herdr', ['--session', 'archon', 'session', 'stop', 'archon', '--json'])
      end
    ensure
      capture.call('herdr', ['--session', 'archon', 'session', 'stop', 'archon', '--json'])
    end
  end
end
