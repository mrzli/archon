require 'fileutils'
require 'json'
require_relative 'helpers'
require_relative 'docker'
require_relative 'codex'
require_relative 'laptop_power_limit'

def setup(product_version_file:, udev_rules_dir:, systemd_unit_dir:, powercap_zone:, charger_online_file:)
  return unless parse_options

  repo_root = File.expand_path('..', __dir__)
  home = ENV.fetch('HOME')
  # A computer without the file is not a model that any step looks for.
  product_version = File.file?(product_version_file) ? File.read(product_version_file).strip : ''

  remove_unwanted_packages
  remove_superwhisper
  remove_unwanted_webapps(home)
  install_applications
  install_voice_ai
  install_packages
  install_development_environments
  install_mise_tools
  install_ruby_gems
  install_ai_clis
  install_claude_plugins
  install_vscode_extensions(repo_root)
  install_home_files(repo_root, home)
  link_agent_instructions
  configure_voice_ai
  configure_rootless_docker(home)
  configure_laptop_power_limit(repo_root, product_version: product_version, udev_rules_dir: udev_rules_dir,
                                          systemd_unit_dir: systemd_unit_dir,
                                          powercap_zone: powercap_zone, charger_online_file: charger_online_file)
  install_archon_cli(repo_root, home)
  install_user_skills(home)
  configure_codex
  configure_claude_settings(home)
  configure_lazyvim(home)
  configure_bash(home)
  remove_default_projects_directory(home)
  reload_hyprland

  puts "\nSetup complete. Open a new terminal or run: source ~/.bashrc"
  report_waiting_migrations(home, ENV['XDG_STATE_HOME'])
end

# Setup never runs migrations. It is finished at this point, so a failure here only warns.
def report_waiting_migrations(home, state_home)
  # Loaded here, so that code that cannot load is such a failure too.
  require_relative '../components/archon-cli/lib/archon/commands/migrate/migrate'
  count = Archon::Migrate.waiting(home: home, state_home: state_home).length
  return if count.zero?

  puts "\n#{count == 1 ? '1 migration is' : "#{count} migrations are"} waiting. Run: arc migrate run"
rescue StandardError, ScriptError => error
  warn "Could not check for waiting migrations: #{error.message}"
end

def remove_unwanted_packages
  log_step 'Removing unwanted packages'
  run 'omarchy', 'pkg', 'drop', 'aether', 'obsidian'
end

def remove_superwhisper
  log_step 'Removing Superwhisper'
  if package_installed?('superwhisper-bin')
    # Dropping only the package would leave its service and bar plugin.
    run 'omarchy', 'remove', 'dictation', 'superwhisper'
  else
    log_info 'Superwhisper is not installed; skipping'
  end
end

def remove_unwanted_webapps(home)
  log_step 'Removing unwanted web apps'
  applications = File.join(home, '.local/share/applications')
  %w[Basecamp HEY Spotify Netflix].each do |webapp|
    if Dir.glob("**/#{webapp}.desktop", base: applications).empty?
      log_info "#{webapp} is not installed; skipping"
    else
      # Setup logs the removal; skip Omarchy's desktop notification.
      run({ 'OMARCHY_REMOVE_NOTIFY' => 'false' }, 'omarchy', 'webapp', 'remove', webapp)
    end
  end
end

def install_applications
  log_step 'Installing optional applications'
  [
    ['steam', 'Steam', 'gaming', 'steam'],
    ['visual-studio-code-bin', 'VS Code', 'editor', 'vscode']
  ].each do |package, name, group, application|
    if package_installed?(package)
      log_info "#{name} is already installed; skipping"
    else
      log_info "Installing #{name}"
      run 'omarchy', 'install', group, application
    end
  end

  battlenet_launcher = File.join(ENV.fetch('HOME'), 'Games/battlenet/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe')
  if File.file?(battlenet_launcher)
    log_info 'Battle.net is already installed; skipping'
  else
    log_info 'Installing Battle.net'
    run 'omarchy', 'install', 'gaming', 'battlenet'
  end
end

def install_voice_ai
  log_step 'Installing Voice AI'
  # With the packages present, Omarchy's installer asks for no confirmation.
  run 'omarchy', 'pkg', 'add', 'wtype', 'voxtype-bin'
  # The installer creates the configuration when it is missing.
  config = File.join(ENV.fetch('HOME'), '.config/voxtype/config.toml')
  if dictation_backend_selected?('voxtype') && path_exists?(config)
    log_info 'Voxtype is already installed and selected; skipping'
  else
    log_info 'Installing Voxtype'
    run 'omarchy', 'install', 'dictation', 'voxtype'
  end
end

def dictation_backend_selected?(backend)
  # The command fails when no backend is selected, which is expected after a removal.
  selected = IO.popen(%w[omarchy default dictation], err: File::NULL, &:read).strip
  $?.success? && selected == backend
end

def configure_voice_ai
  log_step 'Configuring GPU-accelerated dictation'
  variants = JSON.parse(capture('voxtype', 'info', 'variants', '--json'))
  unless variants.fetch('variants').any? { |variant| variant['binary_name'] == 'voxtype-vulkan' && variant['installed'] }
    raise 'The Vulkan variant is missing; update voxtype-bin before running setup again'
  end

  run 'voxtype', 'setup', '--download', '--model', 'large-v3-turbo', '--no-post-install'
  unless variants['active_variant'] == 'whisper-vulkan'
    run 'sudo', 'voxtype', 'setup', 'variant', '--to', 'voxtype-vulkan'
  end

  # Keep the model resident for low latency. The service override selects NVIDIA.
  settings = {
    'engine' => 'whisper',
    'audio.max_duration_secs' => 300,
    'whisper.mode' => 'local',
    'whisper.model' => 'large-v3-turbo',
    'whisper.gpu_isolation' => false,
    'whisper.on_demand_loading' => false,
    'whisper.gpu_device' => 0,
    # Lets a dictation be pasted again.
    'history.enabled' => true
  }
  current = JSON.parse(capture('voxtype', 'config', 'get', '--json'))
  settings.each do |key, value|
    run 'voxtype', 'config', 'set', key, value.to_s unless current[key] == value
  end

  run 'systemctl', '--user', 'daemon-reload'
  run 'systemctl', '--user', 'enable', 'voxtype.service'
  run 'systemctl', '--user', 'restart', 'voxtype.service'
  log_info 'After the model loads, verify the GPU backend with: voxtype info accel'
end

def install_packages
  aur_packages = [
    # 'package-name'
  ]
  unless aur_packages.empty?
    log_step 'Installing AUR packages'
    run 'omarchy', 'pkg', 'aur', 'add', *aur_packages
  end

  repository_packages = [
    'tokei',       # Source code statistics
    'gitleaks',    # Secret scanning for the global pre-push hook
    'foliate',     # E-book reader
    'qbittorrent', # BitTorrent client
    'dbeaver',     # Database client
    'blender',     # 3D creation suite
    'img2pdf',     # Convert images to PDF
    'perf',        # Linux kernel performance profiler
    'ccache',      # Compiler cache, for C++ builds such as trading-app's
    'nlohmann-json', # JSON library for C++, for trading-app's builds
    'clang',       # C/C++ compiler and clangd, for the clangd-lsp Claude plugin and the VS Code clangd extension
    'github-cli',  # GitHub CLI, for signing in and the git credential helper
    # Headless GUI tests: virtual X server, single-app Wayland compositor, and output configuration
    'xorg-server-xvfb', 'cage', 'wlr-randr',
    # LaTeX-to-PDF compilation, recommended fonts, and latexmk build automation
    'texlive-latexrecommended', 'texlive-fontsrecommended', 'texlive-binextra',
    # Scanner support, network scanner discovery, and graphical scanning application
    'sane', 'sane-airscan', 'simple-scan'
  ]
  log_step 'Installing repository packages'
  run 'omarchy', 'pkg', 'add', *repository_packages
end

def install_development_environments
  log_step 'Installing development environments'
  %w[ruby python node bun go rust zig].each do |environment|
    # Omarchy installs Rust with rustup rather than mise.
    installed = environment == 'rust' ? rustup_installed? : mise_tool_installed?(environment)
    installed &&= command_available?('rails') if environment == 'ruby'
    installed &&= command_available?('uv') if environment == 'python'
    installed &&= mise_tool_installed?('zls') if environment == 'zig'
    if installed
      log_info "#{environment} is already installed; skipping"
    else
      log_info "Installing #{environment}"
      run 'omarchy', 'install', 'dev-env', environment.to_s
    end
  end
end

def rustup_installed?
  cargo_home = ENV.fetch('CARGO_HOME', File.join(ENV.fetch('HOME'), '.cargo'))
  File.executable?(File.join(cargo_home, 'bin/rustup'))
end

def install_mise_tools
  log_step 'Installing mise tools'
  [
    'pnpm',      # Node.js package manager
    'shellcheck' # Shell script linter
  ].each do |tool|
    if mise_tool_installed?(tool)
      log_info "#{tool} is already installed via mise; skipping"
    else
      log_info "Installing #{tool}"
      run 'mise', 'use', '--global', tool
    end
  end
end

def mise_tool_installed?(tool)
  JSON.parse(capture('mise', 'ls', '--global', '--installed', '--json', tool)).any? do |version|
    version['installed'] && version['version'] != 'system'
  end
end

def install_ruby_gems
  log_step 'Installing Ruby gems'
  [
    'ruby-lsp' # Ruby language server, used by the Claude Code ruby-lsp plugin
  ].each do |gem|
    if system('mise', 'exec', 'ruby', '--', 'gem', 'list', '--installed', '--exact', gem, out: File::NULL)
      log_info "#{gem} is already installed; skipping"
    else
      log_info "Installing #{gem}"
      run 'mise', 'exec', 'ruby', '--', 'gem', 'install', gem
    end
  end
end

def install_ai_clis
  log_step 'Installing AI coding CLIs'
  # Omarchy 4.6 ships these as optional packages, so a fresh install has neither.
  %w[claude codex].each do |agent|
    if !system('omarchy', 'install', 'ai', 'cli', '--check', agent, out: File::NULL)
      log_info "Installing #{agent}"
      run 'omarchy', 'install', 'ai', 'cli', agent
    elsif agent == 'claude' && !package_installed?('claude-code')
      # The check also finds the claude command in ~/.local/bin, which only starts the package's program.
      log_info 'Installing claude-code'
      run 'omarchy', 'pkg', 'add', 'claude-code'
    else
      log_info "#{agent} is already installed; skipping"
    end
  end
end

def install_claude_plugins
  log_step 'Installing Claude Code plugins'
  marketplace = 'claude-plugins-official'
  # Outside the terminal's foreground, Herdr does not flag this pane as a Claude session.
  claude = %w[setsid -w claude]
  # A fresh Claude Code install does not know this marketplace yet.
  if JSON.parse(capture(*claude, 'plugin', 'marketplace', 'list', '--json')).any? { |entry| entry['name'] == marketplace }
    log_info "#{marketplace} marketplace is already added; skipping"
  else
    run(*claude, 'plugin', 'marketplace', 'add', "anthropics/#{marketplace}")
  end
  installed = JSON.parse(capture(*claude, 'plugin', 'list', '--json')).map { |plugin| plugin['id'] }
  [
    'clangd-lsp', # C/C++ code intelligence; clangd comes from the clang package setup installs
    'ruby-lsp'    # Ruby code intelligence; uses the ruby-lsp gem
  ].each do |name|
    plugin = "#{name}@#{marketplace}"
    if installed.include?(plugin)
      log_info "#{plugin} is already installed; skipping"
    else
      run(*claude, 'plugin', 'install', plugin, '--scope', 'user')
    end
  end
end

def install_vscode_extensions(repo_root)
  log_step 'Installing VS Code extensions'
  extensions = File.readlines(File.join(repo_root, 'data/vscode-extensions.txt'), chomp: true)
                   .reject { |line| line.match?(/^\s*(#|$)/) }
  installed_extensions = capture('code', '--list-extensions').downcase.lines.map(&:chomp)
  extensions.each do |extension|
    if installed_extensions.include?(extension.downcase)
      log_info "#{extension} is already installed; skipping"
    else
      log_info "Installing #{extension}"
      run 'code', '--install-extension', extension
      installed_extensions << extension.downcase
    end
  end
  report_unlisted_vscode_extensions(installed_extensions, extensions)
end

def report_unlisted_vscode_extensions(installed_extensions, extensions)
  unlisted = installed_extensions - extensions.map(&:downcase)
  return if unlisted.empty?

  log_info 'Installed but not in data/vscode-extensions.txt:'
  unlisted.each { |extension| log_info "  #{extension}" }
end

def install_home_files(repo_root, home)
  home_source = File.join(repo_root, 'data/home')

  log_step 'Removing managed home directories'
  canonical_home = capture('realpath', '-m', '--', home).chomp
  File.foreach(File.join(repo_root, 'data/home-replace-directories.txt'), chomp: true) do |relative_dir|
    next if relative_dir.empty? || relative_dir.start_with?('#')

    destination = File.join(home, relative_dir)
    canonical_destination = capture('realpath', '-m', '--', destination).chomp
    unless canonical_destination.start_with?("#{canonical_home}/")
      raise "Invalid managed home directory: #{relative_dir}"
    end

    if path_exists?(destination)
      FileUtils.rm_r(destination)
      log_info "Removed ~/#{relative_dir}"
    else
      log_info "~/#{relative_dir} does not exist; skipping"
    end
  end

  log_step 'Installing home files'
  run 'rsync', '-a', "--exclude-from=#{repo_root}/data/home-copy-ignore.txt", "#{home_source}/", "#{home}/"
end

def link_agent_instructions
  log_step 'Linking agent instructions'
  # Without harness names, Omarchy links only the agents whose configuration directory exists, and also
  # ~/.config/AGENTS.md. It skips targets that are already linked and keeps a differing existing file as .bak.
  run 'omarchy', 'agent', 'instructions'
end

def install_archon_cli(repo_root, home)
  archon_cli_source = File.join(repo_root, 'components/archon-cli')

  log_step 'Installing Archon CLI'
  FileUtils.mkdir_p(["#{home}/.local/bin", "#{home}/.local/lib/archon"])
  run 'rsync', '-a', "#{archon_cli_source}/bin/", "#{home}/.local/bin/"
  # Replace the library in one step so earlier setup failures never leave the CLI without it.
  run 'rsync', '-a', '--delete', '--exclude=*.md', "#{archon_cli_source}/lib/archon/", "#{home}/.local/lib/archon/"
end

def install_user_skills(home)
  log_step 'Installing user skills from mrzli/skills'
  data_home = ENV['XDG_DATA_HOME'].to_s.empty? ? "#{home}/.local/share" : ENV['XDG_DATA_HOME']
  skills_repo = File.join(data_home, 'archon', 'skills')
  github_git = ['git', '-c', 'credential.helper=', '-c', 'credential.helper=!gh auth git-credential']
  FileUtils.mkdir_p(File.dirname(skills_repo))
  if File.directory?("#{skills_repo}/.git")
    run(*github_git, '-C', skills_repo, 'pull', '--ff-only')
  else
    run(*github_git, 'clone', '--depth', '1', 'https://github.com/mrzli/skills.git', skills_repo)
  end
  # Git does not retain empty directories after the final skill is deleted.
  FileUtils.mkdir_p("#{skills_repo}/skills")
  # The skills repository owns the linking rules for its layout.
  run({ 'HOME' => home }, 'bash', "#{skills_repo}/scripts/sync-skills.sh", '--user')
end

def configure_claude_settings(home)
  log_step 'Configuring Claude Code settings'
  settings_file = "#{home}/.claude/settings.json"
  managed = {
    'statusLine' => { 'type' => 'command', 'command' => 'bash ~/.claude/statusline-command.sh' },
    'cleanupPeriodDays' => 365 # Keep transcripts for a year instead of the default 30 days.
  }
  # A resumed session keeps the model it was saved on. The opus alias follows the newest Opus, so resumed sessions use it.
  managed_env = { 'ANTHROPIC_MODEL' => 'opus' }
  FileUtils.mkdir_p(File.dirname(settings_file))
  # Claude Code also writes this file, so only the managed keys are changed.
  settings = File.exist?(settings_file) ? JSON.parse(File.read(settings_file)) : {}
  env = settings.fetch('env', {})
  if settings.slice(*managed.keys) == managed && env.slice(*managed_env.keys) == managed_env
    log_info 'Claude Code settings are already configured; skipping'
  else
    settings.merge!(managed)
    settings['env'] = env.merge(managed_env)
    File.write(settings_file, "#{JSON.pretty_generate(settings)}\n")
    log_info 'Configured Claude Code settings'
  end
end

def configure_lazyvim(home)
  log_step 'Enabling LazyVim REST extra'
  lazyvim_file = "#{home}/.config/nvim/lazyvim.json"
  rest_extra = 'lazyvim.plugins.extras.util.rest'
  FileUtils.mkdir_p(File.dirname(lazyvim_file))
  lazyvim = File.exist?(lazyvim_file) ? JSON.parse(File.read(lazyvim_file)) : {}
  if lazyvim.fetch('extras', nil)&.include?(rest_extra)
    log_info 'LazyVim REST extra is already enabled; skipping'
  else
    lazyvim['extras'] = (lazyvim['extras'] || []) + [rest_extra]
    File.write(lazyvim_file, "#{JSON.pretty_generate(lazyvim)}\n")
    log_info 'Enabled LazyVim REST extra'
  end
end

def configure_bash(home)
  bashrc_file = "#{home}/.bashrc"
  source_line = 'source "${XDG_CONFIG_HOME:-$HOME/.config}/archon/bashrc"'
  bashrc = File.exist?(bashrc_file) ? File.read(bashrc_file) : ''
  if bashrc.lines.map(&:chomp).include?(source_line)
    log_info 'Bash configuration is already loaded; skipping'
  else
    log_info 'Adding managed Bash configuration to ~/.bashrc'
    File.open(bashrc_file, 'a') { |file| file.write("\n#{source_line}\n") }
  end
end

def reload_hyprland
  log_step 'Reloading Hyprland configuration'
  if ENV['HYPRLAND_INSTANCE_SIGNATURE'].to_s.empty?
    log_info 'Hyprland is not running; it loads the new configuration when it starts'
    return
  end
  run 'hyprctl', 'reload'
  errors = JSON.parse(capture('hyprctl', '-j', 'configerrors')).reject(&:empty?)
  raise "Hyprland configuration errors:\n#{errors.join("\n")}" unless errors.empty?
end

def remove_default_projects_directory(home)
  log_step 'Removing the default ~/Projects directory'
  if path_exists?("#{home}/Projects")
    Dir.rmdir("#{home}/Projects")
    log_info 'Removed ~/Projects'
  else
    log_info '~/Projects does not exist; skipping'
  end
rescue Errno::ENOTEMPTY
  raise '~/Projects is not empty. Move or remove its contents, then run setup again.'
end

def parse_options
  ARGV.each do |argument|
    case argument
    when '-h', '--help'
      puts usage
      return
    else
      warn "Unknown option: #{argument}\n\n#{usage}"
      exit 2
    end
  end
  true
end

def usage
  <<~TEXT
    Usage: setup.sh [OPTIONS]

    Options:
      -h, --help  Show this help and exit

    Directories listed in data/home-replace-directories.txt are always deleted and recreated.
    Other home files are preserved and data/home is copied as an overlay.
  TEXT
end
