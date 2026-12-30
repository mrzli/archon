require_relative 'test_helpers'

check('mise installs tools despite system executables and skips repeat installations', :tools) do |repo, _home, bin, env|
  File.symlink("#{bin}/go", "#{bin}/rustc")
  File.write("#{env.fetch('SYSTEM_FIXTURE')}/mise-tools.json", '{}')
  2.times do
    _, error, status = Open3.capture3(env, RbConfig.ruby, '-r', "#{repo}/setup/setup.rb",
                                    '-e', 'install_development_environments; install_mise_tools')
    assert status.success?, error
  end
  installs = commands(env).reject { |args| args[0, 2] == %w[mise ls] }
  assert installs == %w[ruby python node bun go rust zig].map { |tool| %W[omarchy install dev-env #{tool}] } +
                     %w[pnpm shellcheck].map { |tool| %W[mise use --global #{tool}] }
end

check('mise requires installed versions and rejects system passthrough', :tools) do |repo, _home, _bin, env|
  state = "#{env.fetch('SYSTEM_FIXTURE')}/mise-tools.json"
  tools = JSON.parse(File.read(state))
  tools['pnpm'] = [{ 'version' => 'system', 'installed' => true }]
  tools['go'] = [{ 'version' => '1.0', 'installed' => false }]
  tools['zls'] = []
  File.write(state, JSON.generate(tools))
  _, error, status = Open3.capture3(env, RbConfig.ruby, '-r', "#{repo}/setup/setup.rb",
                                  '-e', 'install_development_environments; install_mise_tools')
  assert status.success?, error
  installs = commands(env).reject { |args| args[0, 2] == %w[mise ls] }
  assert installs == [*%w[go rust zig].map { |tool| %W[omarchy install dev-env #{tool}] },
                      *%w[pnpm shellcheck].map { |tool| %W[mise use --global #{tool}] }]
end

check('Ruby LSP and Claude Code plugins install once on a fresh Claude Code', :tools) do |repo, _home, _bin, env|
  2.times do
    _, error, status = Open3.capture3(env, RbConfig.ruby, '-r', "#{repo}/setup/setup.rb",
                                    '-e', 'install_ruby_gems; install_claude_plugins')
    assert status.success?, error
  end
  installs = commands(env).reject { |args| args.include?('list') }
  claude = [%w[plugin marketplace add anthropics/claude-plugins-official],
            %w[plugin install clangd-lsp@claude-plugins-official --scope user],
            %w[plugin install ruby-lsp@claude-plugins-official --scope user]]
  assert installs == [%w[mise exec ruby -- gem install ruby-lsp],
                      *claude.flat_map { |arguments| [%w[setsid -w claude] + arguments, ['claude', *arguments]] }]
end

check('AI CLIs install when missing and are skipped once installed', :tools) do |repo, _home, _bin, env|
  2.times do
    _, error, status = Open3.capture3(env, RbConfig.ruby, '-r', "#{repo}/setup/setup.rb",
                                    '-e', 'install_ai_clis')
    assert status.success?, error
  end
  calls = commands(env)
  assert calls == [%w[omarchy install ai cli --check claude], %w[omarchy install ai cli claude],
                   %w[omarchy install ai cli --check codex], %w[omarchy install ai cli codex],
                   %w[omarchy install ai cli --check claude], %w[pacman -Q claude-code],
                   %w[omarchy install ai cli --check codex]]
end

check('AI CLI installation skips an agent that is already installed', :tools) do |repo, _home, _bin, env|
  %w[ai-cli-claude claude-code].each { |marker| FileUtils.touch("#{env.fetch('SYSTEM_FIXTURE')}/#{marker}") }
  _, error, status = Open3.capture3(env, RbConfig.ruby, '-r', "#{repo}/setup/setup.rb",
                                  '-e', 'install_ai_clis')
  assert status.success?, error
  assert commands(env) == [%w[omarchy install ai cli --check claude], %w[pacman -Q claude-code],
                           %w[omarchy install ai cli --check codex], %w[omarchy install ai cli codex]]
end

check("AI CLI installation restores a missing claude-code package despite Archon's claude command, and a second run installs nothing", :tools) do |repo, _home, _bin, env|
  # Omarchy's check finds the command, and there is no package.
  %w[ai-cli-claude ai-cli-codex].each { |marker| FileUtils.touch("#{env.fetch('SYSTEM_FIXTURE')}/#{marker}") }
  2.times do
    _, error, status = Open3.capture3(env, RbConfig.ruby, '-r', "#{repo}/setup/setup.rb",
                                    '-e', 'install_ai_clis')
    assert status.success?, error
  end
  installs = commands(env).reject { |args| args.include?('--check') || args.first == 'pacman' }
  assert installs == [%w[omarchy pkg add claude-code]]
end

check('web app removal skips absent apps and suppresses removal notifications', :applications) do |repo, home, _bin, env|
  launcher = "#{home}/.local/share/applications/nested/HEY.desktop"
  FileUtils.mkdir_p(File.dirname(launcher))
  File.write(launcher, "[Desktop Entry]\n")
  File.write("#{File.dirname(launcher)}/Fizzy.desktop", "[Desktop Entry]\n")
  File.write("#{home}/.local/share/applications/Netflix.desktop", "[Desktop Entry]\n")
  _, error, status = run_operation(repo, env, 'remove_unwanted_webapps(home)')
  assert status.success?, error
  assert commands(env).select { |args| args[0, 2] == %w[omarchy webapp] } ==
         [%w[omarchy webapp remove HEY], %w[omarchy webapp remove Netflix]]
  assert File.read("#{env.fetch('SYSTEM_FIXTURE')}/webapp-notify") == 'false'
end

check('Hyprland reload fails on configuration errors and is skipped outside a session', :hyprland) do |repo, _home, _bin, env|
  _, error, status = run_operation(repo, env, 'reload_hyprland')
  assert status.success?, error
  assert commands(env) == [%w[hyprctl reload], %w[hyprctl -j configerrors]]
  _, error, status = run_operation(repo, env.merge('HYPRLAND_ERRORS' => '["line 3: bad keyword"]'), 'reload_hyprland')
  assert status.exitstatus == 1
  assert error.include?('line 3: bad keyword'), error
  calls = commands(env).length
  _, error, status = run_operation(repo, env.merge('HYPRLAND_INSTANCE_SIGNATURE' => nil), 'reload_hyprland')
  assert status.success?, error
  assert commands(env).length == calls
end

check('help and invalid arguments do not provision', :none) do |repo, _home, _bin, env|
  assert run_main(repo, env, '--help').last.success?
  assert run_main(repo, env, '--unknown').last.exitstatus == 2
  %w[-d --rootless-docker --delete-managed-home-dirs].each do |option|
    assert run_main(repo, env, option).last.exitstatus == 2
  end
  assert commands(env).empty?
end

check('bootstrap runs setup with the available Ruby and passes its arguments', :tools) do |repo, _home, bin, env|
  File.symlink(RbConfig.ruby, "#{bin}/ruby")
  output, error, status = Open3.capture3(env, '/bin/bash', "#{repo}/setup.sh", '--help')
  assert status.success?, error
  assert output.include?('Usage: setup.sh')
  assert commands(env).empty?
end

check('repeat runs preserve user files and avoid duplicate configuration', :full) do |repo, home, _bin, env|
  FileUtils.mkdir_p(["#{home}/Projects", "#{home}/.claude"])
  File.write("#{home}/.claude/settings.json", '{"theme": "dark", "env": {"CLAUDE_CODE_EXTRA": "kept", "ANTHROPIC_MODEL": "sonnet"}}')
  # A clean Omarchy 4.5 install ships Superwhisper as the selected dictation backend.
  state = env.fetch('SYSTEM_FIXTURE')
  FileUtils.touch("#{state}/superwhisper-bin")
  File.write("#{state}/dictation-backend", "superwhisper\n")
  2.times do |run|
    output, error, status = run_setup(repo, env)
    assert status.success?, error
    assert output.include?("Installed but not in data/vscode-extensions.txt:\n      unlisted.extension\n")
    assert !File.exist?("#{home}/Projects")
    # Only the second run finds the settings already configured and skips them.
    assert output.include?('Claude Code settings are already configured; skipping') == (run == 1)
  end
  assert File.read("#{home}/personal-file") == "preserve\n"
  assert File.read("#{home}/managed-file") == "managed\n"
  output, error, status = Open3.capture3(env, RbConfig.ruby, "#{home}/.local/bin/archon", '--help')
  assert status.success?, error
  assert output.include?('Usage: archon')
  assert File.symlink?("#{home}/.local/bin/arc")
  assert JSON.parse(File.read("#{home}/.config/nvim/lazyvim.json"))['extras'] == ['lazyvim.plugins.extras.util.rest']
  claude_settings = JSON.parse(File.read("#{home}/.claude/settings.json"))
  assert claude_settings['theme'] == 'dark'
  assert claude_settings['statusLine'] == { 'type' => 'command', 'command' => 'bash ~/.claude/statusline-command.sh' }
  assert claude_settings['cleanupPeriodDays'] == 365
  assert claude_settings['env'] == { 'CLAUDE_CODE_EXTRA' => 'kept', 'ANTHROPIC_MODEL' => 'opus' }
  assert File.read("#{home}/.bashrc").scan('source ').length == 1
  assert commands(env).none? { |args| args.include?('existing.extension') }
  assert commands(env).count { |args| args.include?('clone') } == 1
  assert commands(env).count { |args| args.include?('pull') } == 1
  assert File.readlines("#{env.fetch('XDG_DATA_HOME')}/archon/skills/scripts/sync.log").size == 2
  %w[voxtype.service.d/10-archon.conf docker.service].each do |service|
    relative = ".config/systemd/user/#{service}"
    assert File.read("#{home}/#{relative}") == File.read("#{repo}/data/home/#{relative}")
  end
  assert File.read("#{home}/.config/systemd/user/voxtype.service.d/10-archon.conf").include?('Environment=VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json')
  calls = commands(env)
  removal = %w[omarchy remove dictation superwhisper]
  installer = %w[omarchy install dictation voxtype]
  assert calls.count(removal) == 1 && calls.count(installer) == 1
  # The installer starts the service, so a later restart must pick up the installed override.
  assert calls.index(removal) < calls.index(installer)
  assert calls.index(installer) < calls.index { |args| args.first == 'rsync' }
  assert calls.index { |args| args.first == 'rsync' } < calls.index(%w[systemctl --user restart voxtype.service])
  # Installing the agents must precede the steps that use them.
  ai_cli = calls.index { |args| args[0, 3] == %w[omarchy install ai] }
  assert ai_cli < calls.index { |args| args.first == 'setsid' }
  assert ai_cli < calls.index { |args| args.first == 'codex' }
  # Linking needs the shared instructions file, which the home-file copy installs.
  instructions = %w[omarchy agent instructions]
  # The log holds both runs, and each links after its own home-file copy.
  assert calls.count(instructions) == 2
  home_copy = ->(args) { args.first == 'rsync' && args.any? { |a| a.start_with?('--exclude-from=') } }
  assert calls.select { |args| home_copy.(args) || args == instructions } ==
         [calls.find(&home_copy), instructions] * 2
end

check('a fresh home gets Claude Code settings with the managed model variable', :none) do |repo, home, _bin, env|
  _, error, status = run_operation(repo, env, 'configure_claude_settings(home)')
  assert status.success?, error
  settings = JSON.parse(File.read("#{home}/.claude/settings.json"))
  assert settings == {
    'statusLine' => { 'type' => 'command', 'command' => 'bash ~/.claude/statusline-command.sh' },
    'cleanupPeriodDays' => 365,
    'env' => { 'ANTHROPIC_MODEL' => 'opus' }
  }
end

check('agent instructions are delegated to Omarchy on every run', :tools) do |repo, _home, _bin, env|
  2.times do
    _, error, status = run_operation(repo, env, 'link_agent_instructions')
    assert status.success?, error
  end
  assert commands(env) == [%w[omarchy agent instructions]] * 2
end

check('a populated ~/Projects fails setup and keeps its contents', :none) do |repo, home, _bin, env|
  FileUtils.mkdir_p("#{home}/Projects")
  File.write("#{home}/Projects/.keep", 'user data')
  _, error, status = run_operation(repo, env, 'remove_default_projects_directory(home)')
  assert status.exitstatus == 1
  assert error.include?('~/Projects is not empty')
  assert File.read("#{home}/Projects/.keep") == 'user data'
end

check('skills install runs the sync script from the checkout for the target home', :skills) do |repo, home, _bin, env|
  checkout = "#{env.fetch('XDG_DATA_HOME')}/archon/skills"
  2.times do
    _, error, status = run_operation(repo, env, 'install_user_skills("#{home}/target")')
    assert status.success?, error
  end
  assert File.readlines("#{checkout}/scripts/sync.log", chomp: true) == ["#{home}/target --user"] * 2
  assert commands(env).map { |args| args.values_at(0, -2, -1) } ==
         [['git', 'https://github.com/mrzli/skills.git', checkout], %w[git pull --ff-only]]

  # The script requires the skills directory, which Git drops after the final skill is deleted.
  FileUtils.rm_r("#{checkout}/skills")
  _, error, status = run_operation(repo, env, 'install_user_skills(home)')
  assert status.success?, error
  assert Dir.empty?("#{checkout}/skills")
end

check('failed skills updates and syncs fail setup', :skills) do |repo, _home, _bin, env|
  checkout = "#{env.fetch('XDG_DATA_HOME')}/archon/skills"
  _, error, status = run_operation(repo, env, 'install_user_skills(home)')
  assert status.success?, error
  _, error, status = run_operation(repo, env.merge('FAIL_COMMAND' => 'git'), 'install_user_skills(home)')
  assert !status.success?, error
  assert File.readlines("#{checkout}/scripts/sync.log").size == 1
  _, error, status = run_operation(repo, env.merge('SYNC_STATUS' => '1'), 'install_user_skills(home)')
  assert !status.success?, error
end

check('default setup replaces managed directories', :files) do |repo, home, _bin, env|
  FileUtils.mkdir_p(["#{repo}/data/home/.config/managed", "#{home}/.config/managed"])
  File.write("#{repo}/data/home/.config/managed/current", 'current')
  2.times do |index|
    service = '.config/systemd/user/docker.service'
    File.write("#{repo}/data/home/#{service}", "[Service]\nExecStart=/#{'updated-' * index}launcher\n")
    File.write("#{home}/.config/managed/obsolete", 'obsolete')
    _, error, status = run_operation(repo, env, 'install_home_files(repo, home)')
    assert status.success?, error
    assert Dir.children("#{home}/.config/managed") == ['current']
    assert File.read("#{home}/#{service}") == File.read("#{repo}/data/home/#{service}")
    assert File.read("#{home}/personal-file") == "preserve\n"
  end
end

check('Battle.net installs once and skips the installed launcher on reruns', :applications) do |repo, _home, _bin, env|
  2.times do
    _, error, status = run_operation(repo, env, 'install_applications')
    assert status.success?, error
  end
  assert commands(env).count { |args| args == %w[omarchy install gaming battlenet] } == 1
end

check('Superwhisper removal runs Omarchy\'s remover once and skips when the package is absent', :voice) do |repo, _home, _bin, env|
  removal = %w[omarchy remove dictation superwhisper]
  _, error, status = run_operation(repo, env, 'remove_superwhisper')
  assert status.success?, error
  assert !commands(env).include?(removal)

  FileUtils.touch("#{env.fetch('SYSTEM_FIXTURE')}/superwhisper-bin")
  2.times do
    _, error, status = run_operation(repo, env, 'remove_superwhisper')
    assert status.success?, error
  end
  assert commands(env).count(removal) == 1
end

check('voice AI adds the packages first and runs the installer only until Voxtype is selected', :voice) do |repo, _home, _bin, env|
  packages = %w[omarchy pkg add wtype voxtype-bin]
  installer = %w[omarchy install dictation voxtype]
  2.times do
    _, error, status = run_operation(repo, env, 'install_voice_ai')
    assert status.success?, error
    assert !error.include?('No dictation backend'), 'The expected missing selection was reported'
  end
  calls = commands(env)
  assert calls.count(packages) == 2
  assert calls.count(installer) == 1
  assert calls.index(packages) < calls.index(installer)
end

check('voice AI runs the installer again when the Voxtype configuration is missing', :voice) do |repo, home, _bin, env|
  installer = %w[omarchy install dictation voxtype]
  _, error, status = run_operation(repo, env, 'install_voice_ai')
  assert status.success?, error
  FileUtils.rm("#{home}/.config/voxtype/config.toml")
  _, error, status = run_operation(repo, env, 'install_voice_ai')
  assert status.success?, error
  assert commands(env).count(installer) == 2
  assert File.exist?("#{home}/.config/voxtype/config.toml")
end

check('voice AI runs the installer when another dictation backend is selected', :voice) do |repo, home, _bin, env|
  File.write("#{env.fetch('SYSTEM_FIXTURE')}/dictation-backend", "other\n")
  FileUtils.mkdir_p("#{home}/.config/voxtype")
  FileUtils.touch("#{home}/.config/voxtype/config.toml")
  _, error, status = run_operation(repo, env, 'install_voice_ai')
  assert status.success?, error
  assert commands(env).include?(%w[omarchy install dictation voxtype])
end

check('GPU dictation requests the model and skips unchanged settings and variant on reruns', :voice) do |repo, _home, _bin, env|
  _, error, status = run_operation(repo, env, 'configure_voice_ai')
  assert status.success?, error
  first_run_count = commands(env).length
  _, error, status = run_operation(repo, env, 'configure_voice_ai')
  assert status.success?, error
  later_calls = commands(env).drop(first_run_count)
  assert later_calls.none? { |args| args[0, 2] == %w[sudo voxtype] || args[0, 3] == %w[voxtype config set] }
  calls = commands(env)
  download = %w[voxtype setup --download --model large-v3-turbo --no-post-install]
  switch = %w[sudo voxtype setup variant --to voxtype-vulkan]
  assert calls.select { |args| args[0, 2] == %w[voxtype setup] } == [download, download]
  assert calls.select { |args| args[0, 2] == %w[sudo voxtype] } == [switch]
  settings = calls.select { |args| args[0, 3] == %w[voxtype config set] }
  assert settings.sort == [
    %w[voxtype config set audio.max_duration_secs 300],
    %w[voxtype config set whisper.model large-v3-turbo],
    %w[voxtype config set whisper.gpu_isolation false],
    %w[voxtype config set whisper.on_demand_loading false],
    %w[voxtype config set whisper.gpu_device 0],
    %w[voxtype config set history.enabled true]
  ].sort
  assert calls.index(download) < calls.index(switch)
  assert calls.index(switch) < calls.index(settings.first)
  assert calls.index(settings.last) < calls.index(%w[systemctl --user restart voxtype.service])
  assert later_calls.include?(%w[systemctl --user restart voxtype.service])
end

check('failed voice downloads preserve configuration and do not switch or restart Voxtype', :voice) do |repo, _home, _bin, env|
  assert run_operation(repo, env.merge('FAIL_VOICE_DOWNLOAD' => '1'), 'configure_voice_ai').last.exitstatus == 1
  assert commands(env).none? { |args|
    args[0, 2] == %w[sudo voxtype] || args[0, 3] == %w[voxtype config set] || args.include?('voxtype.service')
  }
end

check('missing Vulkan variant stops before downloading a model', :voice) do |repo, _home, _bin, env|
  _, error, status = run_operation(repo, env.merge('NO_VULKAN' => '1'), 'configure_voice_ai')
  assert status.exitstatus == 1
  assert error.include?('Vulkan variant is missing')
  assert commands(env).none? { |args| args[0, 3] == %w[voxtype setup --download] }
end

check('failed commands stop setup', :full) do |repo, _home, _bin, env|
  output, _, status = run_setup(repo, env.merge('FAIL_COMMAND' => 'omarchy'))
  assert status.exitstatus == 1
  assert commands(env).length == 1 && commands(env).first.first == 'omarchy'
  assert !output.include?('Setup complete.')
end

check('setup provisions Codex model, subagent, navigation, and status-line settings', :codex) do |repo, _home, _bin, env|
  2.times do
    _, error, status = run_operation(repo, env, 'configure_codex')
    assert status.success?, error
    assert !error.include?('codex startup log'), 'Codex log was shown after success'
  end
  edits = JSON.parse(File.read("#{env.fetch('SYSTEM_FIXTURE')}/codex-edits.json"))
  keys = edits.map { |edit| edit.fetch('keyPath') }
  assert !edits.empty? && keys.uniq == keys
  assert edits.all? { |edit| edit['mergeStrategy'] == 'replace' && edit.key?('value') }
  # Alt+Up/Down stay free for Herdr workspace navigation.
  assert (keys & %w[tui.keymap.chat.edit_queued_message tui.keymap.chat.prompt_stack_back]).length == 2
end

check('Codex configuration failures stop setup', :codex) do |repo, _home, _bin, env|
  assert run_operation(repo, env.merge('FAIL_COMMAND' => 'codex'), 'configure_codex').last.exitstatus == 1
  # Setup notices the exit when it reads the reply in the first case, and when it writes in the second.
  %w[before-reply before-next-request].each do |crash|
    _, error, status = run_operation(repo, env.merge('CODEX_CRASH' => crash), 'configure_codex')
    assert status.exitstatus == 1
    assert error.include?('codex startup log') && error.include?('exited before replying'), "#{crash}: #{error}"
  end
end

check('CLI installation copies Ruby directly without Bun or build tooling', :cli) do |repo, home, bin, env|
  assert !File.exist?("#{bin}/bun")
  _, error, status = run_operation(repo, env, 'install_archon_cli(repo, home)')
  assert status.success?, error
  assert commands(env).none? { |args| args.include?('bun') }
  assert File.exist?("#{home}/.local/lib/archon/cli.rb")
end

check('managed deletion rejects entries that resolve to home or outside it', :files) do |repo, home, _bin, env|
  File.write("#{repo}/outside-keep", 'safe')
  ['.', '..', '../outside', '.config/../..', './'].each do |entry|
    File.write("#{repo}/data/home-replace-directories.txt", "#{entry}\n")
    _, error, status = run_operation(repo, env, 'install_home_files(repo, home)')
    assert status.exitstatus == 1, "#{entry} was accepted"
    assert error.include?('Invalid managed home directory'), error
    assert File.read("#{home}/personal-file") == "preserve\n"
  end
  assert File.read("#{repo}/outside-keep") == 'safe'
end

check('managed deletion confines absolute entries to home and removes files and dangling links', :files) do |repo, home, _bin, env|
  FileUtils.mkdir_p(["#{home}/.config/managed", "#{home}/.config/hypr"])
  File.write("#{home}/.config/managed/obsolete", 'obsolete')
  File.write("#{home}/.config/managed-file", 'obsolete')
  File.symlink("#{home}/missing-target", "#{home}/.config/dangling")
  File.write("#{repo}/data/home-replace-directories.txt", "/.config/managed\n.config/managed-file\n.config/dangling\n")
  2.times do
    _, error, status = run_operation(repo, env, 'install_home_files(repo, home)')
    assert status.success?, error
  end
  assert !File.exist?("#{home}/.config/managed") && !File.exist?("#{home}/.config/managed-file")
  assert !File.symlink?("#{home}/.config/dangling")
  assert File.read("#{home}/.config/hypr/hyprland.lua") == "-- existing user configuration\n"
end

check('managed deletion rejects symlinks outside home', :files) do |repo, home, _bin, env|
  outside = "#{repo}/outside"
  FileUtils.mkdir_p([outside, "#{home}/.config"])
  File.write("#{outside}/keep", 'safe')
  File.symlink(outside, "#{home}/.config/managed")
  _, error, status = run_operation(repo, env, 'install_home_files(repo, home)')
  assert status.exitstatus == 1
  assert error.include?('Invalid managed home directory')
  assert File.read("#{outside}/keep") == 'safe'
end

check('rootless setup needs no sudo or dependency installation on a second run', :docker) do |repo, home, _bin, env|
  first_output, error, status = run_operation(repo, env, 'configure_rootless_docker(home)')
  assert status.success?, error
  first_run_count = commands(env).length
  second_output, error, status = run_operation(repo, env, 'configure_rootless_docker(home)')
  assert status.success?, error
  second_run = commands(env).drop(first_run_count)
  assert second_run.none? { |args| args.first == 'sudo' }
  assert first_output.include?('Existing rootful Docker data is preserved')
  assert !second_output.include?('rootful') && !second_output.include?('Log out'), second_output
  assert second_run.none? { |args| args[0, 3] == %w[omarchy pkg add] && (args & %w[rootlesskit slirp4netns]).any? }
  assert second_run.any? { |args| args.first == 'docker' && args.include?('info') }
  assert commands(env).take(first_run_count).include?(%w[systemctl --user start docker.service])
  assert second_run.none? { |args| args[0, 2] == ['systemctl', '--user'] && %w[start restart].include?(args[2]) }
  %w[subuid subgid].each do |file|
    assert File.read("#{env['SYSTEM_FIXTURE']}/#{file}") == "other:100000:65536\ndeveloper:165536:65536\n"
  end
  calls = commands(env)
  assert calls.count { |args| args.first == 'curl' } == 1
  assert calls.index { |args| args.first == 'docker' && args.include?('info') } < calls.index(%w[sudo systemctl disable --now docker.service docker.socket])
  assert calls.none? { |args| args.include?('aur') || args.include?('sudoless-docker') }
  assert File.executable?("#{home}/.local/lib/archon-docker/dockerd-rootless.sh")
end

check('rootless setup handles missing subid files and enabled but inactive rootful Docker', :docker) do |repo, _home, _bin, env|
  state = env.fetch('SYSTEM_FIXTURE')
  %w[subuid subgid].each { |file| File.unlink("#{state}/#{file}") }
  File.write("#{state}/is-active", 'no')
  _, error, status = run_operation(repo, env, 'configure_rootless_docker(home)')
  assert status.success?, error
  %w[subuid subgid].each do |file|
    assert File.read("#{state}/#{file}") == "developer:100000:65536\n"
    assert commands(env).include?(['sudo', 'touch', "/etc/#{file}"])
  end
  assert commands(env).include?(%w[sudo systemctl disable --now docker.service docker.socket])
end

check('rootless setup repairs changed state on later runs', :docker) do |repo, home, _bin, env|
  _, error, status = run_operation(repo, env, 'configure_rootless_docker(home)')
  assert status.success?, error
  first_run_count = commands(env).length
  state = env.fetch('SYSTEM_FIXTURE')
  File.unlink("#{state}/slirp4netns")
  File.write("#{state}/subuid", "other:100000:65536\ndeveloper:165536:1000\n")
  File.write("#{state}/linger", 'no')
  File.write("#{state}/is-active", 'yes')
  File.write("#{state}/groups", 'developer wheel docker')
  _, error, status = run_operation(repo, env, 'configure_rootless_docker(home)')
  assert status.success?, error
  later_calls = commands(env).drop(first_run_count)
  assert later_calls.include?(%w[omarchy pkg add slirp4netns])
  assert later_calls.select { |args| args.first == 'sudo' } == [
    %w[sudo usermod --add-subuids 166536-232071 developer],
    %w[sudo loginctl enable-linger developer],
    %w[sudo systemctl disable --now docker.service docker.socket],
    %w[sudo gpasswd -d developer docker]
  ]
end

check('rootless Docker restarts only when its launcher, subordinate IDs or unit file changed', :docker) do |repo, home, _bin, env|
  restarts = -> { commands(env).count { |args| args == %w[systemctl --user restart docker.service] } }
  _, error, status = run_operation(repo, env.merge('DOCKER_START_TIME' => '1000'), 'configure_rootless_docker(home)')
  assert status.success?, error
  expect_restarts = ->(expected) { assert restarts.call == expected, "expected #{expected} restarts, got #{restarts.call}" }
  expect_restarts.call(0)
  _, error, status = run_operation(repo, env.merge('DOCKER_VERSION' => '30.0.0', 'DOCKER_START_TIME' => '2000'),
                                   'configure_rootless_docker(home)')
  assert status.success?, error
  expect_restarts.call(1)
  File.write("#{env.fetch('SYSTEM_FIXTURE')}/subuid", "other:100000:65536\ndeveloper:165536:1000\n")
  _, error, status = run_operation(repo, env.merge('DOCKER_VERSION' => '30.0.0', 'DOCKER_START_TIME' => '3000'),
                                   'configure_rootless_docker(home)')
  assert status.success?, error
  expect_restarts.call(2)
  unit = "#{home}/.config/systemd/user/docker.service"
  FileUtils.mkdir_p(File.dirname(unit))
  File.write(unit, "[Service]\n")
  File.utime(2500, 2500, unit)
  _, error, status = run_operation(repo, env.merge('DOCKER_VERSION' => '30.0.0'), 'configure_rootless_docker(home)')
  assert status.success?, error
  expect_restarts.call(2)
  File.utime(4000, 4000, unit)
  _, error, status = run_operation(repo, env.merge('DOCKER_VERSION' => '30.0.0'), 'configure_rootless_docker(home)')
  assert status.success?, error
  expect_restarts.call(3)
end

check('launcher follows Docker upgrades without script edits', :docker) do |repo, home, _bin, env|
  _, error, status = run_operation(repo, env, 'configure_rootless_docker(home)')
  assert status.success?, error
  _, error, status = run_operation(repo, env.merge('DOCKER_VERSION' => '30.0.0'), 'configure_rootless_docker(home)')
  assert status.success?, error
  downloads = commands(env).select { |args| args.first == 'curl' }
  assert downloads.length == 2
  assert downloads.last.any? { |arg| arg.include?('/docker-v30.0.0/') }
  assert File.read("#{home}/.local/lib/archon-docker/version").strip == '30.0.0'
end

check('corrupted launcher download fails before changing services', :docker) do |repo, home, _bin, env|
  _, error, status = run_operation(repo, env.merge('BAD_DOWNLOAD' => '1'), 'configure_rootless_docker(home)')
  assert status.exitstatus == 1
  assert error.include?('failed')
  assert !File.exist?("#{home}/.local/lib/archon-docker/dockerd-rootless.sh")
  assert commands(env).none? { |args| args.first == 'systemctl' && args.include?('docker.service') }
end

check('a rootful response fails before disabling the old daemon', :docker) do |repo, _home, _bin, env|
  _, error, status = run_operation(repo, env.merge('ROOTFUL_DOCKER' => '1'), 'configure_rootless_docker(home)')
  assert status.exitstatus == 1
  assert error.include?('did not start in rootless mode')
  assert !commands(env).include?(%w[sudo systemctl disable --now docker.service docker.socket])
end

check('Bash and the desktop session use the same rootless socket', :none) do |_repo, _home, _bin, _env|
  config = File.expand_path('../../data/home/.config', __dir__)
  %w[archon/bashrc uwsm/env.d/20-archon-docker.sh].each do |file|
    output, error, status = Open3.capture3(
      { 'XDG_CONFIG_HOME' => config, 'XDG_RUNTIME_DIR' => '/run/user/1000', 'DOCKER_HOST' => 'unix:///var/run/docker.sock' },
      '/bin/bash', '--noprofile', '--norc', '-c', '. "$1"; printf "%s" "$DOCKER_HOST"', 'bash', "#{config}/#{file}"
    )
    assert status.success?, error
    assert output == 'unix:///run/user/1000/docker.sock'
  end
end

LAPTOP = 'Legion Pro 7 16IAX10H'
RULE = '90-archon-laptop-power-limit.rules'
DROP_IN = 'nvidia-powerd.service.d/10-archon-laptop-power-limit.conf'

def powercap_zone(env)
  "#{env.fetch('SYSTEM_FIXTURE')}/powercap-zone"
end

def systemd_unit_dir(env)
  "#{env.fetch('SYSTEM_FIXTURE')}/systemd-units"
end

def charger_online_file(env)
  "#{env.fetch('SYSTEM_FIXTURE')}/charger-online"
end

PLUGGED_IN_LIMITS = %w[90000000 120000000].freeze
BATTERY_LIMITS = %w[35000000 60000000].freeze

# Returns the warnings.
def configure_laptop(repo, env, product_version: LAPTOP)
  rules = "#{env.fetch('SYSTEM_FIXTURE')}/udev-rules"
  operation = "configure_laptop_power_limit(repo, product_version: #{product_version.inspect}, " \
              "udev_rules_dir: #{rules.inspect}, systemd_unit_dir: #{systemd_unit_dir(env).inspect}, " \
              "powercap_zone: #{powercap_zone(env).inspect}, " \
              "charger_online_file: #{charger_online_file(env).inspect})"
  _, error, status = run_operation(repo, env, operation)
  assert status.success?, error
  error
end

def power_limits(env)
  [0, 1].map { |index| File.read("#{powercap_zone(env)}/constraint_#{index}_power_limit_uw").strip }
end

def write_power_limits(env, limits)
  limits.each_with_index { |limit, index| File.write("#{powercap_zone(env)}/constraint_#{index}_power_limit_uw", "#{limit}\n") }
end

def sudo_calls(env)
  commands(env).select { |args| args.first == 'sudo' }
end

def install_rule_call(repo, env)
  ['sudo', 'install', '-D', '-m', '644', "#{repo}/data/system/etc/udev/rules.d/#{RULE}",
   "#{env.fetch('SYSTEM_FIXTURE')}/udev-rules/#{RULE}"]
end

RELOAD_RULES = %w[sudo udevadm control --reload].freeze

def trigger_call(env)
  ['sudo', 'udevadm', 'trigger', '--settle', powercap_zone(env)]
end

def apply_rule_calls(repo, env)
  [install_rule_call(repo, env), RELOAD_RULES, trigger_call(env)]
end

RELOAD_UNITS = %w[sudo systemctl daemon-reload].freeze

def apply_drop_in_calls(repo, env)
  [['sudo', 'install', '-D', '-m', '644', "#{repo}/data/system/etc/systemd/system/#{DROP_IN}",
    "#{systemd_unit_dir(env)}/#{DROP_IN}"], RELOAD_UNITS]
end

DISABLE_THERMALD = %w[sudo systemctl disable --now thermald.service].freeze

check('the laptop gets the power limit rules after thermald stops, and a second run needs no sudo', :laptop) do |repo, _home, _bin, env|
  assert configure_laptop(repo, env).empty?
  assert sudo_calls(env) == [DISABLE_THERMALD, *apply_rule_calls(repo, env), *apply_drop_in_calls(repo, env)]
  assert power_limits(env) == PLUGGED_IN_LIMITS
  assert File.read("#{env.fetch('SYSTEM_FIXTURE')}/udev-rules/#{RULE}") == File.read("#{repo}/data/system/etc/udev/rules.d/#{RULE}")
  first_run_count = commands(env).length
  configure_laptop(repo, env)
  assert commands(env).drop(first_run_count).none? { |args| args.first == 'sudo' }
end

check('a different installed power limit rules file is replaced and applied', :laptop) do |repo, _home, _bin, env|
  state = env.fetch('SYSTEM_FIXTURE')
  %w[is-enabled is-active].each { |property| File.write("#{state}/#{property}", 'no') }
  File.write("#{state}/udev-rules/#{RULE}", "# old rule\n")
  configure_laptop(repo, env)
  assert sudo_calls(env) == [*apply_rule_calls(repo, env), *apply_drop_in_calls(repo, env)]
  assert File.read("#{state}/udev-rules/#{RULE}") == File.read("#{repo}/data/system/etc/udev/rules.d/#{RULE}")
end

check('installed rules are applied again, without installing them, when either live limit differs', :laptop) do |repo, _home, _bin, env|
  configure_laptop(repo, env)
  [0, 1].each do |index|
    File.write("#{powercap_zone(env)}/constraint_#{index}_power_limit_uw", "45000000\n")
    before = sudo_calls(env).length
    assert configure_laptop(repo, env).empty?
    assert sudo_calls(env).drop(before) == [RELOAD_RULES, trigger_call(env)]
    assert power_limits(env) == PLUGGED_IN_LIMITS
  end
end

check('the laptop on battery gets the lower power limits, and a second run needs no sudo', :laptop) do |repo, _home, _bin, env|
  File.write(charger_online_file(env), "0\n")
  assert configure_laptop(repo, env).empty?
  assert sudo_calls(env) == [DISABLE_THERMALD, *apply_rule_calls(repo, env), *apply_drop_in_calls(repo, env)]
  assert power_limits(env) == BATTERY_LIMITS
  before = sudo_calls(env).length
  configure_laptop(repo, env)
  assert sudo_calls(env).length == before
end

check('a changed power source needs no sudo when the live limits followed it', :laptop) do |repo, _home, _bin, env|
  configure_laptop(repo, env)
  before = sudo_calls(env).length
  [["0\n", BATTERY_LIMITS], ["1\n", PLUGGED_IN_LIMITS]].each do |online, limits|
    File.write(charger_online_file(env), online)
    write_power_limits(env, limits)
    assert configure_laptop(repo, env).empty?
    assert sudo_calls(env).length == before
  end
end

check('limits of the other power source are replaced', :laptop) do |repo, _home, _bin, env|
  configure_laptop(repo, env)
  [["0\n", BATTERY_LIMITS], ["1\n", PLUGGED_IN_LIMITS]].each do |online, limits|
    File.write(charger_online_file(env), online)
    before = sudo_calls(env).length
    assert configure_laptop(repo, env).empty?
    assert sudo_calls(env).drop(before) == [RELOAD_RULES, trigger_call(env)]
    assert power_limits(env) == limits
  end
end

check('a missing charger gets the rules installed but not triggered', :laptop) do |repo, _home, _bin, env|
  File.delete(charger_online_file(env))
  assert configure_laptop(repo, env).empty?
  assert sudo_calls(env) == [DISABLE_THERMALD, install_rule_call(repo, env), RELOAD_RULES, *apply_drop_in_calls(repo, env)]
  before = sudo_calls(env).length
  configure_laptop(repo, env)
  assert sudo_calls(env).length == before
end

check('a missing powercap zone gets the rules installed but not triggered', :laptop) do |repo, _home, _bin, env|
  FileUtils.rm_r(powercap_zone(env))
  assert configure_laptop(repo, env).empty?
  assert sudo_calls(env) == [DISABLE_THERMALD, install_rule_call(repo, env), RELOAD_RULES, *apply_drop_in_calls(repo, env)]
  before = sudo_calls(env).length
  configure_laptop(repo, env)
  assert sudo_calls(env).length == before
end

check('limits that stay wrong after the trigger only warn', :laptop) do |repo, _home, _bin, env|
  warning = configure_laptop(repo, env.merge('RULE_DOES_NOTHING' => '1'))
  assert warning.include?('The power limits are still not set'), warning
  assert sudo_calls(env).last(3) == [trigger_call(env), *apply_drop_in_calls(repo, env)]
end

check('thermald that is only enabled or only running is disabled', :laptop) do |repo, _home, _bin, env|
  state = env.fetch('SYSTEM_FIXTURE')
  configure_laptop(repo, env)
  %w[is-enabled is-active].each do |property|
    File.write("#{state}/#{property}", 'yes')
    before = sudo_calls(env).length
    configure_laptop(repo, env)
    assert sudo_calls(env).drop(before) == [DISABLE_THERMALD], property
  end
end

check('the laptop without thermald gets the power limit rules and the drop-in', :laptop) do |repo, _home, _bin, env|
  # systemctl fails both checks for a unit that does not exist.
  %w[is-enabled is-active].each { |property| File.write("#{env.fetch('SYSTEM_FIXTURE')}/#{property}", 'not-found') }
  configure_laptop(repo, env)
  assert sudo_calls(env) == [*apply_rule_calls(repo, env), *apply_drop_in_calls(repo, env)]
end

check('another model keeps its power limits, thermald and nvidia-powerd', :laptop) do |repo, _home, _bin, env|
  configure_laptop(repo, env, product_version: 'XPS 14 9440')
  assert commands(env).empty?
  assert Dir.empty?("#{env.fetch('SYSTEM_FIXTURE')}/udev-rules")
  assert Dir.empty?(systemd_unit_dir(env))
end

check('a different installed nvidia-powerd drop-in is replaced and loaded', :laptop) do |repo, _home, _bin, env|
  configure_laptop(repo, env)
  installed = "#{systemd_unit_dir(env)}/#{DROP_IN}"
  File.write(installed, "# old drop-in\n")
  before = sudo_calls(env).length
  configure_laptop(repo, env)
  assert sudo_calls(env).drop(before) == apply_drop_in_calls(repo, env)
  assert File.read(installed) == File.read("#{repo}/data/system/etc/systemd/system/#{DROP_IN}")
end

check('an installed nvidia-powerd drop-in that systemd has not loaded is only loaded', :laptop) do |repo, _home, _bin, env|
  configure_laptop(repo, env)
  loaded = "#{env.fetch('SYSTEM_FIXTURE')}/loaded-systemd-units"
  # systemd never read the drop-in, and then read an older version of it.
  [-> { FileUtils.rm_r(loaded) }, -> { File.write("#{loaded}/#{DROP_IN}", "# old drop-in\n") }].each do |make_stale|
    make_stale.call
    before = sudo_calls(env).length
    configure_laptop(repo, env)
    assert sudo_calls(env).drop(before) == [RELOAD_UNITS]
  end
end

check('the laptop without nvidia-powerd gets no drop-in', :laptop) do |repo, _home, _bin, env|
  File.write("#{env.fetch('SYSTEM_FIXTURE')}/nvidia-powerd-load-state", 'not-found')
  configure_laptop(repo, env)
  assert sudo_calls(env) == [DISABLE_THERMALD, *apply_rule_calls(repo, env)]
  assert Dir.empty?(systemd_unit_dir(env))
end

check('the nvidia-powerd drop-in is valid and triggers the zone that setup compares', :none) do |_repo, home, _bin, _env|
  drop_in = "#{REPO_ROOT}/data/system/etc/systemd/system/#{DROP_IN}"
  # A stand-in for the service, so that the check does not depend on the NVIDIA driver being installed.
  service = "#{home}/nvidia-powerd.service"
  File.write(service, "[Service]\nExecStart=/usr/bin/true\n")
  FileUtils.mkdir_p("#{service}.d")
  FileUtils.cp(drop_in, "#{service}.d")
  output, status = Open3.capture2e('systemd-analyze', 'verify', '--recursive-errors=no', service)
  assert status.success? && output.empty?, output

  zone = File.read("#{REPO_ROOT}/setup/main.rb")[/powercap_zone: '([^']+)'/, 1]
  commands = File.read(drop_in).gsub(/\\\n\s*/, '').lines(chomp: true).grep(/\AExec/)
  assert commands.length == 1
  # Without "-", a failure would stop nvidia-powerd. Without the timer, the wait would hold up the start.
  assert commands.first.start_with?('ExecStartPost=-/usr/bin/systemd-run --no-block '), commands.first
  assert commands.first.include?(' --on-active='), commands.first
  assert commands.first.end_with?(" /usr/bin/udevadm trigger #{zone}"), commands.first
end

check('the power limit rules are valid, and follow the zone and the charger that setup compares', :none) do |_repo, _home, _bin, _env|
  rules_file = "#{REPO_ROOT}/data/system/etc/udev/rules.d/#{RULE}"
  output, status = Open3.capture2e('udevadm', 'verify', rules_file)
  assert status.success?, output

  main = File.read("#{REPO_ROOT}/setup/main.rb")
  zone = main[/powercap_zone: '([^']+)'/, 1]
  charger_online = main[/charger_online_file: '([^']+)'/, 1]
  charger = File.basename(File.dirname(charger_online))
  rules = File.read(rules_file).gsub(/\\\n\s*/, '').lines.grep(/\AACTION/)
  assert rules.all? { |rule| rule.include?('ACTION=="add|change"') }
  charger_rules, zone_rules = rules.partition { |rule| rule.include?('SUBSYSTEM=="power_supply"') }
  assert charger_rules.length == 1
  [%(KERNEL=="#{charger}"), %(TEST=="#{zone}"), %(RUN+="/usr/bin/udevadm trigger #{zone}")].each do |part|
    assert charger_rules.first.include?(part), part
  end
  assert zone_rules.length == 2
  %w[1 0].zip(zone_rules).each do |online, rule|
    assert rule.include?(%(KERNEL=="#{File.basename(zone)}"))
    assert rule.include?(%(PROGRAM=="/usr/bin/grep -qx #{online} #{charger_online}"))
  end
end

check('setup reads the model and configures the laptop', :full) do |repo, _home, _bin, env|
  File.write("#{env.fetch('SYSTEM_FIXTURE')}/product_version", "#{LAPTOP}\n")
  _, error, status = run_setup(repo, env)
  assert status.success?, error
  assert [*apply_rule_calls(repo, env), *apply_drop_in_calls(repo, env)].all? { |call| commands(env).include?(call) }
end

def write_migration(home, name, body = '')
  directory = "#{home}/projects/personal/mrzli/archon/migrations"
  FileUtils.mkdir_p(directory)
  File.write("#{directory}/#{name}", body)
end

check('setup ends by saying that migrations wait, without running them', :full) do |repo, home, _bin, env|
  write_migration(home, '2026-01-05-first.sh', "touch \"$HOME/migration-ran\"\n")
  output, error, status = run_setup(repo, env)
  assert status.success?, error
  assert output.end_with?("\n1 migration is waiting. Run: arc migrate run\n"), output
  assert !File.exist?("#{home}/migration-ran")
end

check('setup counts the waiting migrations and says nothing when none wait', :cli) do |repo, home, _bin, env|
  notice = lambda do
    output, error, status = run_operation(repo, env, "report_waiting_migrations(home, ENV['XDG_STATE_HOME'])")
    assert status.success?, error
    assert error.empty?, error
    output
  end
  assert notice.call == ''
  %w[2026-01-05-first.sh 2026-02-01-second.sh].each { |name| write_migration(home, name) }
  assert notice.call == "\n2 migrations are waiting. Run: arc migrate run\n"
  record = "#{home}/.local/state/archon/migrations.json"
  FileUtils.mkdir_p(File.dirname(record))
  finished = %w[2026-01-05-first.sh 2026-02-01-second.sh].map do |name|
    { 'name' => name, 'finished_at' => '2026-03-04T04:06:07Z' }
  end
  File.write(record, JSON.generate(finished.take(1)))
  assert notice.call == "\n1 migration is waiting. Run: arc migrate run\n"
  File.write(record, JSON.generate(finished))
  assert notice.call == ''
end

check('a failure to find waiting migrations only warns', :cli) do |repo, home, _bin, env|
  warns = lambda do |reason|
    output, error, status = run_operation(repo, env, "report_waiting_migrations(home, ENV['XDG_STATE_HOME'])")
    assert status.success?, error
    assert output.empty?, output
    assert error.start_with?('Could not check for waiting migrations: ') && error.include?(reason), error
  end
  write_migration(home, 'undated.sh')
  warns.call('undated.sh')
  # Ruby raises a ScriptError, not a StandardError, for code it cannot load.
  File.write("#{repo}/components/archon-cli/lib/archon/commands/migrate/migrate.rb", "def broken(\n")
  warns.call('migrate.rb')
end

report_checks
