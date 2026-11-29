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
      unless %w[kill restart start stop].include?(action)
        warn(action ? "Unknown workspace action: #{action}" : 'Missing workspace action.')
        warn "\n#{help}"
        return { status: 2 }
      end
      valid = options.empty? || (%w[restart start].include?(action) && options.length == 2 &&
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

    # Makes the open projects match a fresh checklist: launches the backend when needed,
    # starts the checked projects, and closes unchecked ones after confirmation. The
    # accepted selection is saved before anything opens, so restart retries a project
    # that fails to open; a project whose close fails stays in it. Returns the status
    # and, when the checklist was accepted, the definitions of the checked projects,
    # which the caller attaches to.
    def sync_projects(backend_name, home:, state_home:, picker:, confirm:, backend:)
      state_path = WorkspaceProjects.selection_path(backend_name, home: home, state_home: state_home)
      previous = WorkspaceProjects.load_selection(state_path).fetch('projects')
      open = backend.fetch(:open_projects).call
      choice = choose_sync(open, saved: previous, home: home, picker: picker)
      return { status: choice.fetch(:status) } if choice.key?(:status)
      projects, wanted, closing = choice.values_at(:projects, :wanted, :closing)
      # Building the definitions first rejects conflicting names before anything changes.
      definitions = backend.fetch(:definitions).call(wanted)
      accepted = projects.select { |project| wanted.include?(project) }
      if open.nil?
        # Saving first keeps the choice for restart when the launch fails.
        save_selection_projects(state_path, accepted)
        # prepare says whether it launched a session. A launched session restores what the
        # backend saved, so its unchecked projects close like any open ones.
        if !wanted.empty? && backend.fetch(:prepare).call
          closing = (backend.fetch(:open_projects).call || []).reject { |entry| wanted.include?(entry.fetch(:directory)) }
          unless closing.empty? || confirm.call(closing_labels(closing, home))
            # Restored first, so that a failed stop still leaves the selection as before.
            save_selection_projects(state_path, previous)
            backend.fetch(:stop_launched).call
            puts 'Cancelled. Stopped the session that this start launched; nothing else was changed.'
            return { status: 0 }
          end
        end
      else
        return { status: 0 } unless confirm_close(closing, confirm: confirm, home: home)
        save_selection_projects(state_path, accepted)
      end
      puts 'No projects selected.' if wanted.empty?
      # Starting an open project again is safe: the backend repairs what it can, such as a stopped tool.
      starting = definitions.select { |definition| File.directory?(definition[:directory]) }
      status = starting.empty? ? 0 : start_checked_projects(starting, backend, home)
      # Closing the project that runs this command ends this process, so it comes last.
      caller_entry = closing.find { |entry| backend.fetch(:hosts_caller).call(entry) }
      kept = (closing - [caller_entry]).reject { |entry| close_project(entry, backend, home) }
      status = 1 unless kept.empty?
      save_kept_projects(state_path, accepted, kept)
      if caller_entry
        puts "Closing #{project_label(caller_entry.fetch(:directory), home)} last, because this command may run in it."
        $stdout.flush
        unless close_project(caller_entry, backend, home)
          status = 1
          save_kept_projects(state_path, accepted, kept + [caller_entry])
        end
      end
      { status: status, definitions: definitions }
    end

    # Shows the checklist with the open projects pre-checked, or the saved selection when
    # none is open. open lists entries with a :directory, or is nil when nothing is
    # running. Returns the status when nothing is to change, otherwise the listed
    # projects, the checked ones, the open directories, and the entries to close.
    def choose_sync(open, saved:, home:, picker:)
      open_directories = (open || []).map { |entry| entry.fetch(:directory) }
      # Open projects whose folders are gone stay listed so that they can be closed.
      discovered = WorkspaceProjects.discover_projects(home)
      missing = (open_directories - discovered).uniq
      projects = (discovered + missing).sort_by { |path| path.split(File::SEPARATOR) }
      return { status: 0 } if no_projects?(projects)
      selection = picker.call(projects, { 'projects' => open_directories.empty? ? saved : open_directories }, home: home, missing: missing)
      unless selection
        puts 'Cancelled.'
        return { status: 0 }
      end
      wanted = selection.fetch('projects')
      { projects: projects, wanted: wanted, open_directories: open_directories,
        closing: (open || []).reject { |entry| wanted.include?(entry.fetch(:directory)) } }
    end

    # Asks before closing anything; declining changes nothing.
    def confirm_close(closing, confirm:, home:)
      return true if closing.empty? || confirm.call(closing_labels(closing, home))
      puts 'Cancelled. Nothing was changed.'
      false
    end

    # Marks projects whose folders are gone, as the checklist does.
    def closing_labels(closing, home)
      closing.map do |entry|
        directory = entry.fetch(:directory)
        label = project_label(directory, home)
        File.directory?(directory) ? label : "#{label} (missing)"
      end
    end

    # Starts each checked project, reporting one that cannot start, such as one whose name another session holds, and continuing.
    def start_checked_projects(definitions, backend, home)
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

    def close_project(entry, backend, home)
      label = project_label(entry.fetch(:directory), home)
      if backend.fetch(:close_project).call(entry)
        puts "Closed #{label}"
        true
      else
        warn "Failed to close #{backend.fetch(:resource_label)}: #{label}"
        false
      end
    end

    # Adds the projects whose close failed back to the accepted selection, because they stay open.
    # The kept ones include restored projects that the checklist did not list, so the
    # result is sorted as the checklist is.
    def save_kept_projects(state_path, accepted, kept)
      return if kept.empty?
      directories = (accepted + kept.map { |entry| entry.fetch(:directory) }).uniq
      save_selection_projects(state_path, directories.sort_by { |path| path.split(File::SEPARATOR) })
    end

    def save_selection_projects(state_path, projects)
      WorkspaceProjects.save_selection(state_path, WorkspaceProjects.load_selection(state_path).merge('projects' => projects))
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
