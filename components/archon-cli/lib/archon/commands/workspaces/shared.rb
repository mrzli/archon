require 'rbconfig'
require_relative 'help'
require_relative 'layout'
require_relative 'project_selection'
require_relative '../../shared/process'

module Archon
  module Workspaces
    extend self

    def run_command(command, arguments, stdio: :inherit)
      result = Shared.run_process(command, arguments, stdio: stdio)
      warn "Could not start command: #{result[:error].message}" if result[:error]
      result[:status] || 1
    end

    # Captures a backend command's output; failures carry stderr and stdout for diagnostics.
    def capture_command(command, arguments)
      result = Shared.run_process(command, arguments)
      output = if result[:error]
                 result[:error].message
               elsif result[:signal]
                 "#{command} was terminated by signal #{result[:signal]}"
               elsif result[:status] == 0
                 result[:stdout].rstrip
               else
                 "#{result[:stderr]}#{result[:stdout]}".strip
               end
      { status: result[:status] || 1, output: output }
    end

    def parse_arguments(arguments, help:)
      if arguments.length == 1 && %w[help -h --help].include?(arguments.first)
        puts help
        return { status: 0 }
      end
      action, *options = arguments
      unless %w[edit kill restart start stop].include?(action)
        warn(action ? "Unknown workspace action: #{action}" : 'Missing workspace action.')
        warn "\n#{help}"
        return { status: 2 }
      end
      valid = options.empty? || (%w[edit restart start].include?(action) && options.length == 2 &&
                                 options.first == '--ai' && AI_COMMANDS.key?(options.last))
      unless valid
        warn "Invalid workspace options: #{options.join(' ')}"
        warn "\n#{help}"
        return { status: 2 }
      end
      { action: action, ai: options.empty? ? DEFAULT_AI : options.last }
    end

    # Reports an empty project checklist and says whether it is empty.
    def no_projects?(projects)
      return false unless projects.empty?
      puts 'No projects found under ~/projects/cloned or ~/projects/personal.'
      true
    end

    def select_projects(backend, home:, state_home:, picker:)
      projects = WorkspaceProjects.discover_projects(home)
      return nil if no_projects?(projects)
      state_path = WorkspaceProjects.selection_path(backend, home: home, state_home: state_home)
      saved = WorkspaceProjects.load_selection(state_path)
      selection = picker.call(projects, saved, home: home, missing: [])
      unless selection
        puts 'Cancelled.'
        return nil
      end
      WorkspaceProjects.save_selection(state_path, saved.merge(selection))
      puts 'No projects selected.' if selection.fetch('projects').empty?
      selection.fetch('projects')
    end

    # Restart reuses the remembered selection instead of showing the checklist.
    def saved_projects(backend, home:, state_home:)
      state_path = WorkspaceProjects.selection_path(backend, home: home, state_home: state_home)
      projects = WorkspaceProjects.load_selection(state_path).fetch('projects')
      puts 'No projects selected.' if projects.empty?
      projects
    end

    def start_projects(definitions, backend)
      status = 0
      definitions.each do |definition|
        unless File.directory?(definition[:directory])
          warn "Skipping #{definition[:session]}: directory does not exist: #{definition[:directory]}"
          next
        end
        if backend.fetch(:has_session).call(definition)
          next unless backend[:start_existing_session]
          result = backend.fetch(:start_existing_session).call(definition)
        else
          result = backend.fetch(:create_project_session).call(definition)
        end
        next if result[:status] == 0
        warn "Failed to start #{backend.fetch(:resource_label)}: #{definition[:session]}"
        warn "Failed to clean up #{backend.fetch(:resource_label)}: #{definition[:session]}" if result[:cleanup_status] && result[:cleanup_status] != 0
        status = 1
      end
      status
    end

    # Reconciles the open projects with a fresh checklist: opens newly checked
    # ones, closes unchecked ones after confirmation, and saves the open set.
    def edit_projects(backend_name, home:, state_home:, picker:, confirm:, backend:)
      choice = choose_edit(backend.fetch(:open_projects).call, home: home, picker: picker,
                                                               resource_label: backend.fetch(:resource_label))
      return choice.fetch(:status) if choice.key?(:status)
      projects, closing = choice.fetch(:projects), choice.fetch(:closing)
      # Building the definitions first rejects conflicting names before anything changes.
      opening = backend.fetch(:definitions).call(choice.fetch(:opening))
      return 0 unless confirm_edit(closing, confirm: confirm, home: home)
      status = opening.empty? ? 0 : open_edited_projects(opening, backend, home)
      # Closing the project that runs this command ends this process, so it comes after saving.
      caller_entry = closing.find { |entry| backend.fetch(:hosts_caller).call(entry) }
      (closing - [caller_entry]).each { |entry| status = 1 unless close_edited_project(entry, backend, home) }
      state_path = WorkspaceProjects.selection_path(backend_name, home: home, state_home: state_home)
      save_open_projects(state_path, projects, backend, closing: [caller_entry].compact)
      if caller_entry
        puts "Closing #{project_label(caller_entry.fetch(:directory), home)} last, because this command may run in it."
        $stdout.flush
        unless close_edited_project(caller_entry, backend, home)
          status = 1
          save_open_projects(state_path, projects, backend, closing: [])
        end
      end
      status
    end

    # Shows the checklist with the open projects pre-checked. open lists entries with a
    # :directory, or is nil when nothing is running. Returns the status when nothing is
    # to change, otherwise the listed projects, the directories to open, and the
    # entries to close.
    def choose_edit(open, home:, picker:, resource_label:)
      if open.nil?
        warn "No Archon #{resource_label}s are running, so nothing changed. Use start to launch them."
        return { status: 1 }
      end
      open_directories = open.map { |entry| entry.fetch(:directory) }
      # Open projects whose folders are gone stay listed so that they can be closed.
      discovered = WorkspaceProjects.discover_projects(home)
      missing = (open_directories - discovered).uniq
      projects = (discovered + missing).sort_by { |path| path.split(File::SEPARATOR) }
      return { status: 0 } if no_projects?(projects)
      selection = picker.call(projects, { 'projects' => open_directories }, home: home, missing: missing)
      unless selection
        puts 'Cancelled.'
        return { status: 0 }
      end
      wanted = selection.fetch('projects')
      { projects: projects, opening: wanted - open_directories,
        closing: open.reject { |entry| wanted.include?(entry.fetch(:directory)) } }
    end

    # Asks before closing anything; declining changes nothing.
    def confirm_edit(closing, confirm:, home:)
      return true if closing.empty? || confirm.call(closing.map { |entry| project_label(entry.fetch(:directory), home) })
      puts 'Cancelled. Nothing was changed.'
      false
    end

    # Reports a project that cannot open, such as one whose name another session holds, and continues.
    def open_edited_projects(definitions, backend, home)
      starter = backend.fetch(:create_backend).call
      definitions.reduce(0) do |status, definition|
        [status, start_projects([definition], starter)].max
      rescue StandardError => error
        warn "Failed to start #{backend.fetch(:resource_label)}: #{project_label(definition[:directory], home)}: #{error.message}"
        1
      end
    rescue StandardError => error
      warn "Failed to start #{backend.fetch(:resource_label)}s: #{error.message}"
      1
    end

    def close_edited_project(entry, backend, home)
      label = project_label(entry.fetch(:directory), home)
      if backend.fetch(:close_project).call(entry)
        puts "Closed #{label}"
        true
      else
        warn "Failed to close #{backend.fetch(:resource_label)}: #{label}"
        false
      end
    end

    def save_open_projects(state_path, projects, backend, closing:)
      closing_directories = closing.map { |entry| entry.fetch(:directory) }
      remaining = (backend.fetch(:open_projects).call || []).map { |entry| entry.fetch(:directory) } - closing_directories
      WorkspaceProjects.save_selection(state_path, WorkspaceProjects.load_selection(state_path)
        .merge('projects' => projects.select { |project| remaining.include?(project) }))
    end

    def project_label(directory, home)
      directory.delete_prefix("#{home}/projects/")
    end

    def confirm_closing(labels, input: $stdin, output: $stdout)
      output.puts "This will close #{labels.length == 1 ? 'this project' : "these #{labels.length} projects"}:"
      labels.each { |label| output.puts "  #{label}" }
      output.write 'Close and continue? [y/N] '
      output.flush
      %w[y yes].include?(input.gets.to_s.strip.downcase)
    end

    def restart_marker(state_directory, backend)
      File.join(state_directory, "workspaces-#{backend}-restart.json")
    end

    # Records restart progress so clients that a restart closes know to reattach.
    def mark_restart(path, started_at:, finished:)
      FileUtils.mkdir_p(File.dirname(path))
      Tempfile.create(['restart', '.json'], File.dirname(path)) do |file|
        file.write(JSON.generate(pid: Process.pid, started_at: started_at, finished: finished))
        file.close
        File.rename(file.path, path)
      end
    end

    # Whether a restart began since the given time and has now finished.
    def wait_for_restart(path, since:, timeout: 60)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      loop do
        marker = JSON.parse(File.read(path))
        return false unless marker['started_at'] >= since
        return true if marker['finished'] || !process_alive?(marker['pid'])
        return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.1
      end
    rescue Errno::ENOENT, JSON::ParserError
      false
    end

    def process_alive?(pid)
      Process.kill(0, pid)
      true
    rescue Errno::ESRCH
      false
    rescue Errno::EPERM
      true
    end

    def attach_after_start(definitions, backend)
      definition = definitions.find { |candidate| backend.fetch(:has_session).call(candidate) }
      definition ? backend.fetch(:attach_session).call(definition) : 0
    end

    def run_detached_stop(arguments, module_path:, entry_point:, log:)
      FileUtils.mkdir_p(File.dirname(log))
      File.open(log, File::WRONLY | File::CREAT | File::APPEND, 0o600) do |output|
        restart = arguments.first == 'restart'
        puts "#{restart ? 'Restarting' : 'Stopping'} workspaces independently; output: #{log}"
        $stdout.flush
        # Preserve the calling server environment, but clear the routing context
        # to prevent recursive detachment.
        code = "exit #{entry_point}(ARGV, environment: {})"
        pid = Process.spawn('setsid', '--wait', RbConfig.ruby, '-r', File.expand_path(module_path), '-e', code, '--', *arguments,
                            in: File::NULL, out: output, err: output)
        _, result = Process.wait2(pid)
        status = result.exitstatus || 1
        warn "Workspace #{restart ? 'restart' : 'shutdown'} failed; see #{log}" unless status == 0
        status
      end
    rescue SystemCallError => error
      warn "Could not start workspace shutdown: #{error.message}"
      1
    end
  end
end
