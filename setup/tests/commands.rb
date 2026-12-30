require 'rbconfig'
require 'fileutils'
require 'json'
name = File.basename($0)
File.open(ENV.fetch('COMMAND_LOG'), 'a') { |file| file.puts(JSON.generate([name, *ARGV])) }
exit 1 if ENV['FAIL_COMMAND'] == name
state = ENV.fetch('SYSTEM_FIXTURE')
case name
when 'codex'
  warn 'codex startup log'
  STDIN.each_line do |line|
    request = JSON.parse(line)
    next unless request.key?('id')

    exit 1 if ENV['CODEX_CRASH'] == 'before-reply'
    # Reopening closes the pipe, so the next write to it fails. STDIN.close would leave it open.
    STDIN.reopen(File::NULL) if ENV['CODEX_CRASH'] == 'before-next-request'
    if request['method'] == 'config/batchWrite'
      edits = request.fetch('params').fetch('edits')
      File.write("#{state}/codex-edits.json", JSON.generate(edits))
    end
    puts JSON.generate({ id: request['id'], result: {} })
    STDOUT.flush
  end
when 'setsid'
  exec(*ARGV.drop_while { |argument| argument.start_with?('-') })
when 'id'
  puts(ARGV.first == '-un' ? 'developer' : ARGV.first == '-u' ? '1000' : File.read("#{state}/groups"))
when 'cat'
  puts File.read(File.join(ENV.fetch('SYSTEM_FIXTURE'), File.basename(ARGV.first)))
when 'test'
  exit(File.exist?(File.join(state, File.basename(ARGV.last))) ? 0 : 1)
when 'pacman'
  if %w[claude-code rootlesskit slirp4netns superwhisper-bin].include?(ARGV.last)
    exit(File.exist?("#{state}/#{ARGV.last}") ? 0 : 1)
  end
when 'omarchy'
  backend = "#{state}/dictation-backend"
  case ARGV
  when %w[default dictation]
    unless File.exist?(backend)
      warn 'No dictation backend configured.'
      exit 1
    end
    puts File.read(backend)
  when %w[install dictation voxtype]
    File.write(backend, "voxtype\n")
    config = File.join(ENV.fetch('HOME'), '.config/voxtype/config.toml')
    FileUtils.mkdir_p(File.dirname(config))
    FileUtils.touch(config)
  when %w[remove dictation superwhisper]
    FileUtils.rm_f("#{state}/superwhisper-bin")
    FileUtils.rm_f(backend) if File.exist?(backend) && File.read(backend).strip == 'superwhisper'
  end
  if ARGV[0, 2] == %w[webapp remove]
    File.write("#{state}/webapp-notify", ENV.fetch('OMARCHY_REMOVE_NOTIFY', 'unset'))
  end
  if ARGV[0, 2] == %w[install dev-env]
    tools = JSON.parse(File.read("#{state}/mise-tools.json"))
    names = ARGV.last == 'zig' ? %w[zig zls] : [ARGV.last]
    if ARGV.last == 'rust'
      rustup = File.join(ENV.fetch('HOME'), '.cargo/bin/rustup')
      FileUtils.mkdir_p(File.dirname(rustup))
      File.write(rustup, "#!/bin/sh\n")
      File.chmod(0o755, rustup)
    else
      names.each { |tool| tools[tool] = [{ 'version' => '1.0', 'installed' => true }] }
      File.write("#{state}/mise-tools.json", JSON.generate(tools))
    end
  end
  if ARGV == %w[install gaming battlenet]
    launcher = File.join(ENV.fetch('HOME'), 'Games/battlenet/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe')
    FileUtils.mkdir_p(File.dirname(launcher))
    FileUtils.touch(launcher)
  end
  if ARGV[0, 2] == %w[pkg add]
    (ARGV & %w[claude-code rootlesskit slirp4netns]).each { |package| FileUtils.touch("#{state}/#{package}") }
  end
  if ARGV[0, 3] == %w[install ai cli]
    # A fixture marker per agent: --check exits 0 only when the marker exists, as Omarchy's does.
    agent = ARGV.last
    marker = "#{state}/ai-cli-#{agent}"
    if ARGV[3] == '--check'
      exit(File.exist?(marker) ? 0 : 1)
    else
      FileUtils.touch(marker)
      FileUtils.touch("#{state}/claude-code") if agent == 'claude'
    end
  end
when 'voxtype'
  case ARGV[0, 2]
  when %w[info variants]
    puts JSON.generate({ 'active_variant' => File.read("#{state}/voice-variant"),
                         'variants' => [{ 'binary_name' => 'voxtype-vulkan', 'installed' => !ENV['NO_VULKAN'] }] })
  when %w[setup --download]
    exit 1 if ENV['FAIL_VOICE_DOWNLOAD']
  when %w[config get]
    puts File.read("#{state}/voice-config.json")
  when %w[config set]
    config = JSON.parse(File.read("#{state}/voice-config.json"))
    config[ARGV[2]] = begin
      JSON.parse(ARGV[3])
    rescue JSON::ParserError
      ARGV[3]
    end
    File.write("#{state}/voice-config.json", JSON.generate(config))
  end
when 'loginctl'
  puts File.read("#{state}/linger")
when 'systemctl'
  if %w[is-enabled is-active].include?(ARGV.first)
    exit(File.read("#{state}/#{ARGV.first}").strip == 'yes' ? 0 : 1)
  end
  if ARGV.first == 'show' && ARGV.last == 'nvidia-powerd.service'
    drop_ins = 'nvidia-powerd.service.d/*.conf'
    # What systemd read at the last daemon-reload, and what is installed now.
    loaded, installed = %w[loaded-systemd-units systemd-units].map do |directory|
      Dir[drop_ins, base: "#{state}/#{directory}"].to_h { |path| [path, File.read("#{state}/#{directory}/#{path}")] }
    end
    puts "LoadState=#{File.read("#{state}/nvidia-powerd-load-state").strip}",
         "DropInPaths=#{loaded.keys.map { |path| "#{state}/systemd-units/#{path}" }.join(' ')}",
         "NeedDaemonReload=#{loaded == installed ? 'no' : 'yes'}"
  end
  started = "#{state}/user-docker-started"
  if ARGV[0, 3] == %w[--user show docker.service]
    puts(File.exist?(started) ? "ActiveState=active\nActiveEnterTimestamp=@#{File.read(started).strip}" :
                                "ActiveState=inactive\nActiveEnterTimestamp=")
  elsif [%w[--user start docker.service], %w[--user restart docker.service]].include?(ARGV)
    File.write(started, ENV.fetch('DOCKER_START_TIME', Time.now.to_i.to_s))
  end
when 'sudo'
  if ARGV[0, 3] == %w[voxtype setup variant]
    File.write("#{state}/voice-variant", 'whisper-vulkan')
  elsif ARGV.first == 'touch'
    FileUtils.touch(File.join(state, File.basename(ARGV.last)))
  elsif ARGV.first == 'install'
    FileUtils.mkdir_p(File.dirname(ARGV[-1])) if ARGV.include?('-D')
    FileUtils.cp(ARGV[-2], ARGV[-1])
  elsif ARGV[0, 2] == %w[udevadm trigger] && !ENV['RULE_DOES_NOTHING']
    # What the installed rules write to the triggered zone, plugged in or on battery.
    plugged_in = File.read("#{state}/charger-online").strip == '1'
    File.write("#{ARGV.last}/constraint_0_power_limit_uw", plugged_in ? "90000000\n" : "35000000\n")
    File.write("#{ARGV.last}/constraint_1_power_limit_uw", plugged_in ? "120000000\n" : "60000000\n")
  elsif ARGV.first == 'loginctl'
    File.write("#{state}/linger", 'yes')
  elsif ARGV == %w[systemctl daemon-reload]
    FileUtils.rm_rf("#{state}/loaded-systemd-units")
    FileUtils.cp_r("#{state}/systemd-units", "#{state}/loaded-systemd-units")
  elsif ARGV.first == 'systemctl'
    %w[is-enabled is-active].each { |property| File.write("#{state}/#{property}", 'no') }
  elsif ARGV.first == 'gpasswd'
    File.write("#{state}/groups", 'developer wheel')
  elsif ARGV.first == 'usermod'
    kind = ARGV[1].delete_prefix('--add-sub').delete_suffix('s')
    first = ARGV[2].split('-').first
    File.open("#{ENV.fetch('SYSTEM_FIXTURE')}/sub#{kind}", 'a') do |file|
      file.puts "#{ARGV[3]}:#{first}:65536"
    end
  end
when 'curl'
  File.write(ARGV.last, ENV['BAD_DOWNLOAD'] ? '(' : "#!/bin/sh\nexit 0\n")
when 'docker'
  if ARGV == ['--version']
    puts "Docker version #{ENV.fetch('DOCKER_VERSION', '29.7.2')}, build fixture"
    exit 0
  end
  puts JSON.generate(ENV['ROOTFUL_DOCKER'] ? ['name=seccomp'] : ['name=seccomp', 'name=rootless'])
when 'hyprctl'
  puts ENV.fetch('HYPRLAND_ERRORS', '[""]') if ARGV == %w[-j configerrors]
when 'code'
  puts "EXISTING.extension\nunlisted.extension" if ARGV.first == '--list-extensions'
when 'git'
  if ARGV.include?('clone')
    FileUtils.mkdir_p(["#{ARGV.last}/.git", "#{ARGV.last}/skills/productivity/example"])
    File.write("#{ARGV.last}/skills/productivity/example/SKILL.md", 'example skill')
    # Records each run, and fails like the real script when the skills directory is missing.
    FileUtils.mkdir_p("#{ARGV.last}/scripts")
    File.write("#{ARGV.last}/scripts/sync-skills.sh", <<~'BASH')
      test -d "$(dirname -- "$0")/../skills" || exit 1
      printf '%s\n' "$HOME $*" >> "$(dirname -- "$0")/sync.log"
      exit "${SYNC_STATUS:-0}"
    BASH
  end
when 'rsync'
  exec '/usr/bin/rsync', *ARGV
when 'mise'
  tools = JSON.parse(File.read("#{state}/mise-tools.json"))
  if ARGV[0, 4] == %w[ls --global --installed --json]
    puts JSON.generate(tools.fetch(ARGV.last, []).select { |version| version['installed'] })
  elsif ARGV[0, 2] == %w[use --global]
    tools[ARGV.last] = [{ 'version' => '1.0', 'installed' => true }]
    File.write("#{state}/mise-tools.json", JSON.generate(tools))
  end
  if ARGV[0, 4] == %w[exec ruby -- gem]
    gems = File.exist?("#{state}/gems.json") ? JSON.parse(File.read("#{state}/gems.json")) : []
    exit(gems.include?(ARGV.last) ? 0 : 1) if ARGV[4] == 'list'
    File.write("#{state}/gems.json", JSON.generate(gems | [ARGV.last])) if ARGV[4] == 'install'
  elsif ARGV[0, 3] == %w[exec ruby --]
    exec RbConfig.ruby, *ARGV.drop(4)
  end
when 'claude'
  plugins = File.exist?("#{state}/claude-plugins.json") ? JSON.parse(File.read("#{state}/claude-plugins.json")) : {}
  marketplaces = plugins.fetch('marketplaces', [])
  installed = plugins.fetch('installed', [])
  if ARGV[0, 3] == %w[plugin marketplace list]
    puts JSON.generate(marketplaces.map { |name| { 'name' => name } })
  elsif ARGV[0, 3] == %w[plugin marketplace add]
    marketplaces |= [ARGV.last.split('/').last]
  elsif ARGV[0, 2] == %w[plugin list]
    puts JSON.generate(installed.map { |id| { 'id' => id } })
  elsif ARGV[0, 2] == %w[plugin install]
    exit 1 unless marketplaces.include?(ARGV[2].split('@').last)
    installed |= [ARGV[2]]
  end
  File.write("#{state}/claude-plugins.json", JSON.generate('marketplaces' => marketplaces, 'installed' => installed))
end
