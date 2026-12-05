require 'pty'
require 'timeout'
require_relative 'workspace_helpers'

VSC = Archon::VisualStudioCode

def vsc_project(home, relative)
  path = File.join(home, 'projects', relative)
  FileUtils.mkdir_p(path)
  path
end

def vsc_launch(projects, slot, run)
  VSC.launch_projects(projects, run: run, target: { slot: slot }, track: ->(*) {}, timeout: 0)
end

def vsc_state_home(fixture)
  File.join(fixture[:home], '.local/state')
end

def vsc_state_path(fixture)
  File.join(vsc_state_home(fixture), 'archon/workspaces/visual-studio-code.json')
end

def vsc_command(fixture, backend, arguments, picker: ->(*) { raise 'must not show the checklist' }, confirm: no_confirmation)
  VSC.run_visual_studio_code(arguments, home: fixture[:home], state_home: vsc_state_home(fixture), run: backend[:run],
                                        picker: picker, confirm: confirm)
end

def vsc_start_picker(workspace, projects)
  ->(*_, **_) { { 'workspace' => workspace, 'projects' => projects } }
end

def vsc_code_calls(backend)
  backend[:calls].count { |command, _| command == 'code' }
end

def vsc_close_calls(backend)
  backend[:calls].count { |_, arguments| arguments.last.to_s.start_with?('hl.dsp.window.close') }
end

def vsc_saved(fixture)
  JSON.parse(File.read(vsc_state_path(fixture)))
end

def vsc_terminal(home)
  PTY.open do |master, slave|
    slave.winsize = [12, 90]
    script = <<~'RUBY'
      launch = lambda do |projects, run:, target:, track:, timeout:|
        File.write(File.join(Dir.home, 'launched.json'), JSON.generate([projects, target.fetch(:slot)]))
      end
      run = ->(_, arguments) { { stdout: arguments == %w[-j clients] ? '[]' : 'ok', stderr: '', status: 0 } }
      exit Archon::VisualStudioCode.run_visual_studio_code(ARGV, run: run, launch: launch)
    RUBY
    pid = Process.spawn(RbConfig.ruby, '-r', File.expand_path('../lib/archon/cli', __dir__), '-e', script, 'start',
                        in: slave, out: slave, err: slave)
    transcript = ''
    read_until = lambda do |text|
      Timeout.timeout(5) do
        until transcript.include?(text)
          IO.select([master])
          transcript << master.read_nonblock(8192)
        end
      end
    end
    begin
      yield master, read_until, transcript
      _, status = Timeout.timeout(5) { Process.wait2(pid) }
      assert slave.echo?, 'terminal echo was not restored'
      while IO.select([master], nil, nil, 0.01)
        transcript << master.read_nonblock(8192)
      end
      [status.exitstatus, transcript]
    ensure
      begin
        Process.kill('KILL', pid)
        Process.wait(pid)
      rescue Errno::ESRCH, Errno::ECHILD
        nil
      end
    end
  end
end

# Models what the code relies on from Omarchy's undocumented o.workspaces.move_window.
# The focused monitor owns the given block of ten global workspace numbers, and
# `helpers` selects how it behaves: :working, :missing (Hyprland reports the Lua
# error), :silent (ok without moving, as with no active window), :skips_first (silent
# for window 0x1 only), or :other_block (each move lands one monitor further along).
# Focusing a window makes its monitor the focused one. `focus_elsewhere_at` moves
# focus to another monitor as the given window opens, and `closes_first_at` closes
# window 0x1 then.
def vsc_hyprland(automatic: true, fail_group: false, launch_failure: nil, block: 0, helpers: :working,
                 focus_elsewhere_at: nil, closes_first_at: nil, stuck: [], group_workspaces: [])
  calls = []
  # Workspaces in Hyprland 0.57's shape: a named workspace, such as the staging one,
  # has a null ID. The fake tracks the staging workspace internally as staging_id.
  place = lambda do |id|
    name = id.negative? ? 'archon-vsc-staging' : id.to_s
    { 'address' => name, 'id' => id.negative? ? nil : id, 'type' => 'normal', 'name' => name }
  end
  clients = [{ 'address' => '0xabc', 'class' => 'com.microsoft.VSCode', 'grouped' => [], 'workspace' => place.call(3), 'at' => [0, 0], 'tags' => [] }]
  staging_id = -99
  # Maps a workspace selector or name to the fake's internal workspace number. Every
  # named workspace maps to the staging one, so a window moved to any named workspace
  # reports the staging name afterward.
  internal = ->(selector) { selector.match?(/\A\d+\z/) ? Integer(selector) : staging_id }
  staging_block = nil
  moves = 0
  workspace, focused, count = 3, nil, 0
  move_group = lambda do |address, destination|
    moved = clients.find { |window| window['address'] == address }
    group = moved['grouped'].empty? ? [address] : moved['grouped']
    clients.select { |window| group.include?(window['address']) }.each { |window| window['workspace'] = place.call(destination) }
  end
  move_window = lambda do |slot|
    assert (1..10).include?(slot), "Slot outside 1-10: #{slot}"
    next if helpers == :skips_first && focused == '0x1'

    move_group.call(focused, block * 10 + slot + 10 * moves)
    moves += 1 if helpers == :other_block
  end
  run = lambda do |command, arguments|
    calls << [command, arguments]
    output, status = 'ok', 0
    if command == 'code'
      equal '--new-window', arguments.first
      count += 1
      block += 4 if count == focus_elsewhere_at
      clients.reject! { |window| window['address'] == '0x1' } if count == closes_first_at
      if count == launch_failure
        status = 1
      else
        client = { 'address' => "0x#{count}", 'class' => 'com.microsoft.VSCode', 'grouped' => [], 'workspace' => place.call(workspace), 'at' => [100, 0], 'tags' => [] }
        target = clients.find { |window| window['address'] == focused }
        if automatic && target && !target['grouped'].empty?
          group = target['grouped'] + [client['address']]
          clients.select { |window| target['grouped'].include?(window['address']) }.each { |window| window['grouped'] = group }
          client['grouped'] = group
        end
        clients << client
        focused = client['address']
      end
    elsif command == 'hyprctl'
      if arguments == %w[-j activeworkspace]
        output = JSON.generate(place.call(workspace))
      elsif arguments == %w[-j clients]
        output = JSON.generate(clients)
      else
        equal 'dispatch', arguments.first
        equal 2, arguments.length
        if (omarchy = /\Ao\.workspaces\.move_window\((\d+), false\)\z/.match(arguments.last))
          if helpers == :missing
            output, status = "error: attempt to index a nil value (global 'o')", 7
          elsif helpers != :silent
            move_window.call(omarchy[1].to_i)
          end
        else
          match = /\Ahl\.dsp\.([\w.]+)\(\{ (.*) \}\)\z/.match(arguments.last)
          assert match, "Expected Lua dispatcher: #{arguments.last}"
          dispatcher = match[1]
          fields = match[2].scan(/(\w+) = ("[^"]*"|true|false)/).to_h.transform_values { |value| JSON.parse(value) }
          client = clients.find { |window| window['address'] == focused }
          case dispatcher
          when 'focus'
            if fields.key?('workspace')
              staging_block ||= block if fields['workspace'].match?(/\Aarchon-vsc-\d+\z/)
              workspace = internal.call(fields['workspace'])
            else
              address = fields.fetch('window').delete_prefix('address:')
              window = clients.find { |candidate| candidate['address'] == address }
              if window
                focused = address
                workspace = internal.call(window['workspace']['name'])
                # A named workspace the launch did not create stays on the focused monitor.
                block = workspace.negative? ? (staging_block || block) : (workspace - 1) / 10
              else
                output, status = 'error: window not found', 7
              end
            end
          when 'window.float' then equal 'disable', fields.fetch('action')
          when 'group.toggle'
            address = fields.fetch('window', "address:#{focused}").delete_prefix('address:')
            clients.find { |window| window['address'] == address }['grouped'] = [address]
          when 'window.tag'
            equal '+archon-vsc', fields.fetch('tag')
            address = fields.fetch('window').delete_prefix('address:')
            clients.find { |window| window['address'] == address }['tags'] |= ['archon-vsc']
          when 'window.close'
            address = fields.fetch('window').delete_prefix('address:')
            unless stuck.include?(address)
              clients.reject! { |window| window['address'] == address }
              clients.each { |window| window['grouped'] -= [address] }
            end
          when 'window.move'
            if fields.key?('workspace')
              equal false, fields.fetch('follow')
              # New groups are assembled on the staging workspace; added tabs go to the group's own workspace.
              destination = fields.fetch('workspace')
              assert destination.match?(/\Aarchon-vsc-\d+\z/) || group_workspaces.include?(destination), "Unexpected workspace move: #{arguments.last}"
              move_group.call(fields.fetch('window').delete_prefix('address:'), internal.call(destination))
            elsif fields.key?('into_group') && !fail_group
              target = clients.find { |window| !window['grouped'].empty? }
              group = target['grouped'] + [focused]
              clients.select { |window| group.include?(window['address']) }.each { |window| window['grouped'] = group }
            end
          else raise "Unexpected dispatcher: #{dispatcher}"
          end
        end
      end
    else
      raise "Unexpected process: #{command}"
    end
    { stdout: output, stderr: '', status: status }
  end
  { run: run, calls: calls, clients: clients }
end

test('VS Code CLI validates arguments and routes aliases and help without external effects') do
  fixture do |fixture|
    %w[hyprctl code pkill].each { |name| write_executable(File.join(fixture[:bin], name), "#!/bin/sh\nexit 99\n") }
    %w[help -h --help].each do |help|
      equal 0, run_archon(['w', 'vsc', help])[:status]
      equal run_archon(['workspaces', 'visual-studio-code', help]), run_archon(['w', 'vsc', help])
    end
    [%w[vsc], %w[vsc kill], %w[vsc edit], %w[vsc start extra], %w[vsc stop extra], %w[vsc help extra]].each do |args|
      equal 2, run_archon(['w', *args])[:status]
    end
    equal 0, run_archon(%w[w vsc start])[:status]
    assert !File.exist?(File.join(fixture[:home], '.local/state/archon'))
    vsc_project(fixture[:home], 'personal/owner/a')
    result = run_archon(%w[w vsc])
    equal 2, result[:status]
    assert result[:stderr].include?(Archon::CommandLine.help_text(VSC::COMMAND))
    assert !File.exist?(File.join(fixture[:home], '.local/state/archon'))
    result = run_archon(%w[w vsc start])
    equal 1, result[:status]
    assert result[:stderr].include?('interactive terminal')
  end
end

test('terminal navigation, toggling, saved defaults, scrolling, and launch order') do
  fixture do |fixture|
    home = fixture[:home]
    projects = (1..12).map { |number| vsc_project(home, "cloned/project-#{number.to_s.rjust(2, '0')}") }
    status, transcript = vsc_terminal(home) do |terminal, wait, _|
      wait.call('Choose workspace')
      terminal.write("0\r")
      wait.call('Choose projects')
      terminal.write("j \e[A \e[B k \e[B \r")
    end
    equal 0, status
    assert transcript.include?('Space: toggle') && transcript.include?('Esc / Ctrl+C: cancel')
    expected = { 'workspace' => 10, 'projects' => [projects[1]], 'windows' => {} }
    state_path = File.join(home, '.local/state/archon/workspaces/visual-studio-code.json')
    equal expected, JSON.parse(File.read(state_path))
    equal [[projects[1]], 10], JSON.parse(File.read(File.join(home, 'launched.json')))
    equal 0o600, File.stat(state_path).mode & 0o777

    status, = vsc_terminal(home) do |terminal, wait, text|
      wait.call('Choose workspace')
      assert text.include?('(*) 10')
      terminal.write("\r")
      wait.call('Choose projects')
      assert text.include?('[x] cloned/project-02')
      terminal.write("k " + 'j' * 11 + " \r")
    end
    equal 0, status
    equal [[projects[0], projects[1], projects[11]], 10], JSON.parse(File.read(File.join(home, 'launched.json')))
  end
end

test('Escape at either prompt and Ctrl+C cancel the entire execution and restore the terminal') do
  fixture do |fixture|
    home = fixture[:home]
    project = vsc_project(home, 'cloned/a')
    path = File.join(home, '.local/state/archon/workspaces/visual-studio-code.json')
    Archon::WorkspaceProjects.save_selection(path, { 'workspace' => 4, 'projects' => [project] })
    before = File.read(path)
    [['Choose workspace', "\e", 0], ['Choose projects', "\e", 0], ['Choose projects', "\u0003", 130]].each do |prompt, key, expected_status|
      status, text = vsc_terminal(home) do |terminal, wait, _|
        wait.call('Choose workspace')
        if prompt == 'Choose projects'
          terminal.write("2\r")
          wait.call(prompt)
        end
        terminal.write(key)
      end
      equal expected_status, status
      assert text.include?('Cancelled.')
      equal before, File.read(path)
      assert !File.exist?(File.join(home, 'launched.json'))
    end
  end
end

test('empty selection is saved and stale projects are not reopened') do
  fixture do |fixture|
    home = fixture[:home]
    project = vsc_project(home, 'cloned/a')
    path = File.join(home, '.local/state/archon/workspaces/visual-studio-code.json')
    Archon::WorkspaceProjects.save_selection(path, { 'workspace' => 2, 'projects' => [File.join(home, 'deleted')] })
    status, = vsc_terminal(home) do |terminal, wait, text|
      wait.call('Choose workspace')
      terminal.write("\r")
      wait.call('Choose projects')
      assert text.include?('[ ] cloned/a')
      terminal.write("\r")
    end
    equal 0, status
    equal({ 'workspace' => 2, 'projects' => [], 'windows' => {} }, Archon::WorkspaceProjects.load_selection(path, workspace: true))
    assert !File.exist?(File.join(home, 'launched.json'))
    File.write(path, '{broken')
    equal 1, run_archon(%w[w vsc start])[:status]
    equal '{broken', File.read(path)
  end
end

[true, false].each do |automatic|
  test("launch groups new windows in order and preserves existing windows, automatic grouping: #{automatic}") do
    backend = vsc_hyprland(automatic: automatic)
    projects = ['/fixture/one space', '/fixture/two', '/fixture/three']
    vsc_launch(projects, 10, backend[:run])
    equal projects.map { |path| ['code', ['--new-window', path]] }, backend[:calls].select { |command, _| command == 'code' }
    backend[:clients].drop(1).each do |client|
      equal %w[0x1 0x2 0x3], client['grouped']
      equal 10, client['workspace']['id']
    end
    equal 3, backend[:clients].first['workspace']['id']
    equal [], backend[:clients].first['grouped']
    equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ window = "address:0x1" })']], backend[:calls].last
  end
end

test('the digit is a slot of the focused monitor, reached through the Omarchy helper') do
  [[3, 13], [10, 20]].each do |slot, id|
    backend = vsc_hyprland(block: 1)
    vsc_launch(['/one', '/two'], slot, backend[:run])
    backend[:clients].drop(1).each { |client| equal id, client['workspace']['id'] }
    equal 3, backend[:clients].first['workspace']['id']
    assert backend[:calls].include?(['hyprctl', ['dispatch', "o.workspaces.move_window(#{slot}, false)"]])
    equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ window = "address:0x1" })']], backend[:calls].last
  end
end

test('launch and grouping failures move opened windows to the target workspace') do
  [{ launch_failure: 2 }, { automatic: false, fail_group: true }].each do |options|
    backend = vsc_hyprland(block: 1, **options)
    raises(/failed|could not group/) { vsc_launch(['/one', '/two'], 5, backend[:run]) }
    backend[:clients].drop(1).each { |client| equal 15, client['workspace']['id'] }
    equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ window = "address:0x1" })']], backend[:calls].last
  end
  backend = vsc_hyprland(launch_failure: 1)
  raises(/failed/) { vsc_launch(['/one'], 5, backend[:run]) }
  equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ workspace = "3" })']], backend[:calls].last
end

test('an Omarchy helper that fails or does not move the window raises without using global numbers') do
  { missing: /o\.workspaces\.move_window\(5, false\) failed \(7\): error: /,
    silent: /did not move VS Code window 0x1 to slot 5; it is on workspace "archon-vsc-staging"/ }.each do |helpers, message|
    backend = vsc_hyprland(helpers: helpers)
    raises(message) { vsc_launch(['/one'], 5, backend[:run]) }

    backend = vsc_hyprland(helpers: helpers, launch_failure: 2)
    _, _, error = capture do
      raises(/code --new-window \/two failed/) { vsc_launch(['/one', '/two'], 5, backend[:run]) }
    end
    assert error.match?(message), error
    assert error.include?('Could not restore VS Code windows'), error
  end

  backend = vsc_hyprland(automatic: false, fail_group: true, helpers: :other_block)
  _, _, error = capture do
    raises(/could not group/) { vsc_launch(['/one', '/two'], 5, backend[:run]) }
  end
  assert error.include?('window 0x2 to slot 5; it is on workspace "15"'), error
end

test('windows go to the monitor that holds them when focus moved to another monitor during the launch') do
  backend = vsc_hyprland(block: 1, focus_elsewhere_at: 2, launch_failure: 2)
  raises(/failed/) { vsc_launch(['/one', '/two'], 3, backend[:run]) }
  equal 13, backend[:clients].last['workspace']['id']
end

test('cleanup moves the remaining windows past a closed window and a window that fails') do
  backend = vsc_hyprland(block: 1, automatic: false, fail_group: true, closes_first_at: 2)
  _, _, error = capture do
    raises(/window closed/) { vsc_launch(['/one', '/two'], 5, backend[:run]) }
  end
  equal ['0xabc', '0x2'], backend[:clients].map { |client| client['address'] }
  equal 15, backend[:clients].last['workspace']['id']
  equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ window = "address:0x2" })']], backend[:calls].last
  assert !error.include?('Could not restore'), error

  backend = vsc_hyprland(launch_failure: 2, closes_first_at: 2)
  raises(/failed/) { vsc_launch(['/one', '/two'], 5, backend[:run]) }
  equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ workspace = "3" })']], backend[:calls].last

  backend = vsc_hyprland(block: 1, automatic: false, fail_group: true, helpers: :skips_first)
  _, _, error = capture do
    raises(/could not group/) { vsc_launch(['/one', '/two'], 5, backend[:run]) }
  end
  equal 'archon-vsc-staging', backend[:clients][1]['workspace']['name']
  equal 15, backend[:clients][2]['workspace']['id']
  assert error.include?('did not move VS Code window 0x1'), error
end

test('a failed window cleanup is reported without hiding the launch failure') do
  run = lambda do |_, arguments|
    output = arguments == %w[-j clients] ? '[]' : (arguments == %w[-j activeworkspace] ? '{"id":2,"name":"2"}' : 'ok')
    output = 'Invalid dispatcher' if arguments.last == 'hl.dsp.focus({ workspace = "2" })'
    { stdout: output, stderr: '', status: 0 }
  end
  _, _, error = capture do
    raises(/Timed out waiting for VS Code/) { vsc_launch(['/one'], 8, run) }
  end
  assert error.include?('Could not restore VS Code windows: Hyprland focus: Invalid dispatcher'), error
end

test('launch timeout and Hyprland dispatcher rejection are reported') do
  calls = []
  run = lambda do |command, arguments|
    calls << [command, arguments]
    output = arguments == %w[-j clients] ? '[]' : (arguments == %w[-j activeworkspace] ? '{"id":2,"name":"2"}' : 'ok')
    { stdout: output, stderr: '', status: 0 }
  end
  raises(/Timed out/) { vsc_launch(['/one'], 8, run) }
  equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ workspace = "2" })']], calls.last
  rejected = ->(*_) { { stdout: 'Invalid dispatcher', stderr: '', status: 0 } }
  raises(/Invalid dispatcher/) { VSC.hypr_dispatch(rejected, 'group.toggle') }
  lua_rejection = ->(*_) { { stdout: 'error: hl.dispatch: expected a dispatcher', stderr: '', status: 7 } }
  raises(/hyprctl dispatch .*failed \(7\): error: hl.dispatch: expected a dispatcher/) do
    VSC.hypr_dispatch(lua_rejection, 'focus', workspace: '1')
  end
end

test('stop requests normal closure of every Code window, preserves other apps, and succeeds repeatedly') do
  fixture do |fixture|
    state_path = File.join(fixture[:home], 'clients.json')
    windows = [{ 'class' => 'com.microsoft.VSCode', 'address' => '0x1' }, { 'class' => 'com.microsoft.VSCode', 'address' => '0x2' },
               { 'class' => 'code-helper', 'address' => '0x3' }, { 'class' => 'terminal', 'address' => '0x4' }]
    File.write(state_path, JSON.generate(windows))
    write_executable(File.join(fixture[:bin], 'hyprctl'), <<~'RUBY')
      #!/usr/bin/env ruby
      require 'json'
      path = File.join(Dir.home, 'clients.json')
      windows = JSON.parse(File.read(path))
      File.open(File.join(Dir.home, 'hyprctl-calls'), 'a') { |file| file.puts(JSON.generate(ARGV)) }
      if ARGV == %w[-j clients]
        puts JSON.generate(windows)
      elsif ARGV.first == 'dispatch' && (match = /\Ahl\.dsp\.window\.close\(\{ window = "address:(0x[0-9a-f]+)" \}\)\z/.match(ARGV.last))
        windows.reject! { |window| window.fetch('address') == match[1] }
        File.write(path, JSON.generate(windows))
        puts 'ok'
      else
        exit 99
      end
    RUBY
    write_executable(File.join(fixture[:bin], 'pkill'), "#!/bin/sh\nexit 99\n")
    result = run_archon(%w[w vsc stop])
    equal 0, result[:status]
    assert result[:stdout].include?('Closed all VS Code windows.')
    equal windows.drop(2), JSON.parse(File.read(state_path))
    calls = File.readlines(File.join(fixture[:home], 'hyprctl-calls')).map { |line| JSON.parse(line) }
    equal [%w[-j clients], ['dispatch', 'hl.dsp.window.close({ window = "address:0x1" })'], ['dispatch', 'hl.dsp.window.close({ window = "address:0x2" })'], %w[-j clients]], calls
    result = run_archon(%w[w vsc stop])
    equal 0, result[:status]
    assert result[:stdout].include?('No VS Code windows running.')
    assert !File.exist?(File.join(fixture[:home], '.local/state/archon'))
  end
end

test('stop waits for windows to disappear and does not force termination on a shutdown veto or failure') do
  calls = []
  listings = 0
  run = lambda do |command, arguments|
    equal 'hyprctl', command
    calls << arguments
    if arguments == %w[-j clients]
      listings += 1
      output = JSON.generate(listings < 3 ? [{ 'class' => 'com.microsoft.VSCode', 'address' => '0x1' }] : [])
    else
      equal ['dispatch', 'hl.dsp.window.close({ window = "address:0x1" })'], arguments
      output = 'ok'
    end
    { stdout: output, stderr: '', status: 0 }
  end
  equal 1, VSC.stop_windows(run: run, timeout: 30)
  equal 3, listings

  stuck = lambda do |command, arguments|
    equal 'hyprctl', command
    output = arguments == %w[-j clients] ? '[{"class":"com.microsoft.VSCode","address":"0x1"}]' : 'ok'
    { stdout: output, stderr: '', status: 0 }
  end
  raises(/did not finish closing/) { VSC.stop_windows(run: stuck, timeout: 0) }
  failed = ->(*_) { { stdout: '', stderr: 'disconnected', status: 1 } }
  fixture do |fixture|
    status, output, error = capture do
      VSC.run_visual_studio_code(['stop'], home: fixture[:home], state_home: vsc_state_home(fixture), run: failed)
    end
    equal 1, status
    assert !output.include?('Closed')
    assert error.include?('disconnected')
  end
end

test('start tags and saves its windows, skips open projects, and adds the rest as tabs to the open group wherever it is') do
  fixture do |fixture|
    a, b, c = %w[a b c].map { |name| vsc_project(fixture[:home], "cloned/#{name}") }
    backend = vsc_hyprland(group_workspaces: %w[7])
    status, output, = capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a, b])) }
    equal 0, status
    assert output.include?('Opened 2 projects in workspace 5.'), output
    equal({ 'workspace' => 5, 'projects' => [a, b], 'windows' => { a => '0x1', b => '0x2' } }, vsc_saved(fixture))
    backend[:clients].drop(1).each { |client| equal ['archon-vsc'], client['tags'] }
    equal [], backend[:clients].first['tags']

    status, output, = capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a, b])) }
    equal 0, status
    assert !output.include?('Opened') && !output.include?('Added'), output
    equal 2, vsc_code_calls(backend)

    # The user moved the group; start adds to it wherever it is instead of starting a second group.
    backend[:clients].drop(1).each { |client| client['workspace'] = { 'id' => 7, 'name' => '7' } }
    status, output, = capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(2, [a, b, c])) }
    equal 0, status
    assert output.include?('Added 1 project to the open group.'), output
    equal 3, vsc_code_calls(backend)
    backend[:clients].drop(1).each do |client|
      equal %w[0x1 0x2 0x3], client['grouped']
      equal 7, client['workspace']['id']
    end
    equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ window = "address:0x3" })']], backend[:calls][-2]
    assert backend[:calls].none? { |_, arguments| arguments.last.to_s.start_with?('o.workspaces.move_window(2') }
    # The workspace choice is not asked for while a group is open, so the remembered one stays.
    equal({ 'workspace' => 5, 'projects' => [a, b, c], 'windows' => { a => '0x1', b => '0x2', c => '0x3' } }, vsc_saved(fixture))
  end
end

test('a saved address whose window lacks the tag or is gone is not Archon\'s, so start opens a new group') do
  fixture do |fixture|
    a = vsc_project(fixture[:home], 'cloned/a')
    backend = vsc_hyprland
    saved = { 'workspace' => 4, 'projects' => [a], 'windows' => { a => '0xabc', File.join(fixture[:home], 'gone') => '0x99' } }
    Archon::WorkspaceProjects.save_selection(vsc_state_path(fixture), saved)
    status, output, = capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(4, [a])) }
    equal 0, status
    assert output.include?('Opened 1 project in workspace 4.'), output
    equal [], backend[:clients].first['grouped']
    equal({ a => '0x1' }, vsc_saved(fixture)['windows'])
    equal 0, vsc_close_calls(backend)
  end
end

test('VS Code start pre-checks open windows, opens new tabs in the group and closes unchecked ones after confirmation') do
  fixture do |fixture|
    a, b, c = %w[a b c].map { |name| vsc_project(fixture[:home], "cloned/#{name}") }
    backend = vsc_hyprland(group_workspaces: %w[5])
    capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a, b])) }
    before = vsc_saved(fixture)
    calls = backend[:calls].length

    shown = []
    status, output, = capture { vsc_command(fixture, backend, ['start'], picker: listing_picker([a, c], shown), confirm: ->(_) { false }) }
    equal 0, status
    assert output.include?('Cancelled. Nothing was changed.'), output
    equal [{ projects: [a, b, c], missing: [], checked: [a, b] }], shown
    equal before, vsc_saved(fixture)
    assert backend[:calls].drop(calls).all? { |_, arguments| arguments == %w[-j clients] }, 'declining changed something'

    labels = []
    status, output, = capture do
      vsc_command(fixture, backend, ['start'], picker: listing_picker([a, c], []), confirm: ->(list) { labels << list; true })
    end
    equal 0, status
    equal [['cloned/b']], labels
    assert output.include?('Added 1 project to the open group.') && output.include?('Closed cloned/b'), output
    equal ['0xabc', '0x1', '0x3'], backend[:clients].map { |client| client['address'] }
    equal %w[0x1 0x3], backend[:clients].last['grouped']
    equal({ 'workspace' => 5, 'projects' => [a, c], 'windows' => { a => '0x1', c => '0x3' } }, vsc_saved(fixture))

    status, = capture { vsc_command(fixture, backend, ['start'], picker: listing_picker([a, b, c], [])) }
    equal 0, status
    equal %w[0x1 0x3 0x4], backend[:clients].last['grouped']
    equal [a, b, c], vsc_saved(fixture)['projects']
  end
end

test('VS Code start asks for the workspace only when no tracked window is open') do
  fixture do |fixture|
    a, b = %w[a b].map { |name| vsc_project(fixture[:home], "cloned/#{name}") }
    backend = vsc_hyprland
    asked = []
    picker = lambda do |_, previous, workspace: false, **_|
      asked << workspace
      { 'workspace' => 3, 'projects' => previous.fetch('projects') | [a, b] }
    end
    equal 0, capture { vsc_command(fixture, backend, ['start'], picker: picker) }.first
    equal 0, capture { vsc_command(fixture, backend, ['start'], picker: picker) }.first
    equal [true, false], asked
    equal [a, b], vsc_saved(fixture)['projects']
  end
end

test('VS Code start lists an open window whose folder is gone as missing and closes it only when unchecked') do
  fixture do |fixture|
    a, b = %w[a b].map { |name| vsc_project(fixture[:home], "cloned/#{name}") }
    backend = vsc_hyprland
    capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a, b])) }
    FileUtils.rm_rf(a)
    shown = []
    equal 0, capture { vsc_command(fixture, backend, ['start'], picker: listing_picker([a, b], shown)) }.first
    equal [{ projects: [a, b], missing: [a], checked: [a, b] }], shown
    equal [a, b], vsc_saved(fixture)['projects']
    status, output, = capture { vsc_command(fixture, backend, ['start'], picker: listing_picker([b], []), confirm: ->(_) { true }) }
    equal 0, status
    assert output.include?('Closed cloned/a'), output
    equal({ 'workspace' => 5, 'projects' => [b], 'windows' => { b => '0x2' } }, vsc_saved(fixture))
  end
end

test('VS Code start reports a window that stays open and keeps it saved') do
  fixture do |fixture|
    a, b = %w[a b].map { |name| vsc_project(fixture[:home], "cloned/#{name}") }
    backend = vsc_hyprland(stuck: ['0x2'])
    capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a, b])) }
    status, _, error = capture do
      VSC.start_windows(vsc_state_path(fixture), home: fixture[:home], run: backend[:run], picker: listing_picker([], []),
                                                confirm: ->(_) { true }, launch: ->(*) { raise 'must not launch' }, timeout: 0)
    end
    equal 1, status
    assert error.include?('Still open after 0 seconds: cloned/b.'), error
    equal({ 'workspace' => 5, 'projects' => [b], 'windows' => { b => '0x2' } }, vsc_saved(fixture))
  end
end

test('VS Code start keeps the windows that opened before a failure tracked and saved') do
  fixture do |fixture|
    a, b, c = %w[a b c].map { |name| vsc_project(fixture[:home], "cloned/#{name}") }
    backend = vsc_hyprland(launch_failure: 3, group_workspaces: %w[5])
    capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a])) }
    status, _, error = capture { vsc_command(fixture, backend, ['start'], picker: listing_picker([a, b, c], [])) }
    equal 1, status
    assert error.include?('Failed to open VS Code windows: code --new-window'), error
    equal %w[0x1 0x2], backend[:clients].last['grouped']
    equal({ 'workspace' => 5, 'projects' => [a, b], 'windows' => { a => '0x1', b => '0x2' } }, vsc_saved(fixture))
  end
end

test('VS Code start saves the expected result before closing, in case closing ends the command') do
  fixture do |fixture|
    a, b = %w[a b].map { |name| vsc_project(fixture[:home], "cloned/#{name}") }
    backend = vsc_hyprland
    capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a, b])) }
    # Closing the window that hosts the command's terminal ends the command.
    run = lambda do |command, arguments|
      raise Interrupt if arguments.last.to_s.start_with?('hl.dsp.window.close')
      backend[:run].call(command, arguments)
    end
    status, = capture { vsc_command(fixture, backend.merge(run: run), ['start'], picker: listing_picker([a], []), confirm: ->(_) { true }) }
    equal 130, status
    # The closing window stays tracked until it is gone, which a later read checks.
    equal({ 'workspace' => 5, 'projects' => [a], 'windows' => { a => '0x1', b => '0x2' } }, vsc_saved(fixture))
  end
end

test('VS Code start that unchecks every open project opens the new ones in that group before closing the rest') do
  fixture do |fixture|
    a, b, c = %w[a b c].map { |name| vsc_project(fixture[:home], "cloned/#{name}") }
    backend = vsc_hyprland(group_workspaces: %w[5])
    capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a, b])) }
    status, output, = capture { vsc_command(fixture, backend, ['start'], picker: listing_picker([c], []), confirm: ->(_) { true }) }
    equal 0, status
    assert output.include?('Closed cloned/a') && output.include?('Closed cloned/b'), output
    equal ['0xabc', '0x3'], backend[:clients].map { |client| client['address'] }
    equal %w[0x3], backend[:clients].last['grouped']
    equal({ 'workspace' => 5, 'projects' => [c], 'windows' => { c => '0x3' } }, vsc_saved(fixture))
  end
end

test('a failure while adding tabs leaves the windows in the group and focuses the first added one, or the original workspace') do
  backend = vsc_hyprland(launch_failure: 3, group_workspaces: %w[5])
  vsc_launch(['/one'], 5, backend[:run])
  raises(/code --new-window \/three failed/) do
    VSC.launch_projects(['/two', '/three'], run: backend[:run], target: { anchor: '0x1' }, track: ->(*) {}, timeout: 0)
  end
  equal %w[0x1 0x2], backend[:clients].last['grouped']
  backend[:clients].drop(1).each { |client| equal 5, client['workspace']['id'] }
  equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ window = "address:0x2" })']], backend[:calls].last
  assert backend[:calls].count { |_, arguments| arguments.last.to_s.start_with?('o.workspaces.move_window') } == 1, 'added tabs were moved to a slot'

  backend = vsc_hyprland(launch_failure: 2, group_workspaces: %w[5])
  vsc_launch(['/one'], 5, backend[:run])
  focus = backend[:calls].length
  raises(/failed/) { VSC.launch_projects(['/two'], run: backend[:run], target: { anchor: '0x1' }, track: ->(*) {}, timeout: 0) }
  equal ['hyprctl', ['dispatch', 'hl.dsp.focus({ workspace = "5" })']], backend[:calls].last
  assert backend[:calls].length > focus
end

# Hyprland 0.57 gives a client on a named workspace no workspace ID, and lists the
# workspace itself with a null ID.
NAMED_WORKSPACE = { 'address' => 'archon-vsc-test', 'type' => 'normal', 'name' => 'archon-vsc-test' }.freeze

test('a group on a named workspace without an ID moves to the slot') do
  backend = vsc_hyprland(block: 1)
  backend[:clients] << { 'address' => '0x7', 'class' => 'com.microsoft.VSCode', 'grouped' => %w[0x7 0x8],
                         'workspace' => NAMED_WORKSPACE.dup, 'at' => [0, 0], 'tags' => [] }
  backend[:clients] << backend[:clients].last.merge('address' => '0x8', 'workspace' => NAMED_WORKSPACE.dup)
  VSC.move_windows_to_slot(backend[:run], %w[0x7 0x8], 2)
  backend[:clients].drop(1).each { |client| equal({ 'id' => 12, 'name' => '12' }, client['workspace'].slice('id', 'name')) }
  equal 1, backend[:calls].count { |_, arguments| arguments.last == 'o.workspaces.move_window(2, false)' }
end

test('start adds tabs to a group on a named workspace without an ID') do
  backend = vsc_hyprland(group_workspaces: %w[archon-vsc-test])
  backend[:clients] << { 'address' => '0x7', 'class' => 'com.microsoft.VSCode', 'grouped' => %w[0x7],
                         'workspace' => NAMED_WORKSPACE.dup, 'at' => [0, 0], 'tags' => [] }
  VSC.launch_projects(['/two'], run: backend[:run], target: { anchor: '0x7' }, track: ->(*) {}, timeout: 0)
  equal %w[0x7 0x1], backend[:clients].last['grouped']
  assert backend[:calls].include?(['hyprctl', ['dispatch', 'hl.dsp.window.move({ workspace = "archon-vsc-test", window = "address:0x1", follow = false })']])
end

test('start selects a renamed numbered workspace by its ID') do
  backend = vsc_hyprland(group_workspaces: %w[7])
  backend[:clients] << { 'address' => '0x7', 'class' => 'com.microsoft.VSCode', 'grouped' => %w[0x7],
                         'workspace' => { 'address' => 'notes', 'id' => 7, 'type' => 'normal', 'name' => 'notes' },
                         'at' => [0, 0], 'tags' => [] }
  VSC.launch_projects(['/two'], run: backend[:run], target: { anchor: '0x7' }, track: ->(*) {}, timeout: 0)
  equal %w[0x7 0x1], backend[:clients].last['grouped']
  assert backend[:calls].include?(['hyprctl', ['dispatch', 'hl.dsp.window.move({ workspace = "7", window = "address:0x1", follow = false })']])
end

test('a failed launch focuses a named or renamed numbered original workspace again') do
  { NAMED_WORKSPACE.merge('id' => nil) => 'archon-vsc-test',
    { 'address' => 'notes', 'id' => 4, 'type' => 'normal', 'name' => 'notes' } => '4' }.each do |active, selector|
    calls = []
    run = lambda do |command, arguments|
      calls << [command, arguments]
      output = arguments == %w[-j clients] ? '[]' : 'ok'
      output = JSON.generate(active) if arguments == %w[-j activeworkspace]
      { stdout: output, stderr: '', status: 0 }
    end
    raises(/Timed out/) { vsc_launch(['/one'], 8, run) }
    equal ['hyprctl', ['dispatch', "hl.dsp.focus({ workspace = \"#{selector}\" })"]], calls.last
  end
end

test('VS Code stop forgets the saved windows it closed and keeps the selection') do
  fixture do |fixture|
    a = vsc_project(fixture[:home], 'cloned/a')
    backend = vsc_hyprland
    capture { vsc_command(fixture, backend, ['start'], picker: vsc_start_picker(5, [a])) }
    status, output, = capture { vsc_command(fixture, backend, ['stop']) }
    equal 0, status
    assert output.include?('Closed all VS Code windows.'), output
    equal [], backend[:clients]
    equal({ 'workspace' => 5, 'projects' => [a], 'windows' => {} }, vsc_saved(fixture))
  end
end

test('saved windows of an invalid shape are rejected without changing the file') do
  fixture do |fixture|
    vsc_project(fixture[:home], 'cloned/a')
    [[], { 'a' => 1 }, { 'a' => 'window' }, 'none'].each do |windows|
      File.write(vsc_state_path(fixture).tap { |path| FileUtils.mkdir_p(File.dirname(path)) },
                 JSON.generate({ 'workspace' => 1, 'projects' => [], 'windows' => windows }))
      before = File.read(vsc_state_path(fixture))
      %w[start stop].each do |action|
        backend = vsc_hyprland
        status, _, error = capture { vsc_command(fixture, backend, [action]) }
        equal 1, status
        assert error.include?('Invalid saved selection'), error
        equal 0, vsc_close_calls(backend)
      end
      equal before, File.read(vsc_state_path(fixture))
    end
  end
end
