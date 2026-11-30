require_relative 'herdr'

module Archon
  module WorkspacesHerdr
    COMMAND = Workspaces.backend_command(
      'herdr', aliases: ['h'], summary: 'Manage Herdr workspaces',
      notes: <<~TEXT.chomp,
        Uses the dedicated Herdr session 'archon'. Stop shuts down that entire session.
        Kill stops ALL Herdr sessions and clears their saved layouts.
      TEXT
      entry: ->(arguments, context) { WorkspacesHerdr.run_workspaces_herdr(arguments, home: context[:home]) }
    )

    def run_workspaces_herdr(arguments, home: Dir.home, state_home: ENV['XDG_STATE_HOME'], environment: ENV, tty: $stdin.tty?,
                             capture: Workspaces.method(:capture_command), run: Workspaces.method(:run_command),
                             start_server: method(:start_server), picker: WorkspaceProjects.method(:pick_projects), confirm: Workspaces.method(:confirm_closing), stop_detached: method(:run_detached_stop))
      parsed = Workspaces.parse_arguments(arguments, command: COMMAND)
      return parsed[:status] if parsed.key?(:status)
      action = parsed[:action]
      inside_herdr = environment['HERDR_ENV'] == '1'
      state_directory = WorkspaceProjects.state_directory(home: home, state_home: state_home)
      state_path = WorkspaceProjects.selection_path('herdr', home: home, state_home: state_home)
      return stop_detached.call(arguments, state_directory) if %w[kill restart stop].include?(action) && inside_herdr
      return kill_all_sessions(capture, state_path: state_path) if action == 'kill'
      marker = Workspaces.restart_marker(state_directory, 'herdr')
      restart_started = Time.now.to_f
      Workspaces.mark_restart(marker, started_at: restart_started, finished: false) if action == 'restart'
      begin
        if %w[restart stop].include?(action)
          stop_session(capture)
          return 0 if action == 'stop'
        end
        if action == 'restart'
          projects = Workspaces.saved_projects('herdr', home: home, state_home: state_home)
          return 0 if projects.empty?
          definitions = project_definitions(projects)
          ensure_server(capture, state_directory, start_server)
          status = Workspaces.start_projects(definitions, create_herdr(state_path: state_path, capture: capture, run: run, ai: parsed[:ai]))
        else
          synced = Workspaces.sync_projects('herdr', home: home, state_home: state_home, picker: picker, confirm: confirm,
            backend: sync_herdr(state_path: state_path, state_directory: state_directory, capture: capture, run: run,
                                start_server: start_server, ai: parsed[:ai],
                                caller_workspace_id: inside_herdr ? environment['HERDR_WORKSPACE_ID'] : nil))
          status = synced.fetch(:status)
          definitions = synced[:definitions]
        end
      ensure
        Workspaces.mark_restart(marker, started_at: restart_started, finished: true) if action == 'restart'
      end
      return status if status != 0 || definitions.to_a.empty? || inside_herdr || !tty
      loop do
        backend = create_herdr(state_path: state_path, capture: capture, run: run, ai: parsed[:ai])
        attached_at = Time.now.to_f
        status = Workspaces.attach_after_start(definitions, backend)
        # A restart from inside Herdr closes this client; reattach once it has finished.
        return status unless Workspaces.wait_for_restart(marker, since: attached_at) && session_running?(capture)
      end
    rescue Interrupt
      puts 'Cancelled.'
      130
    rescue StandardError => error
      warn "Herdr workspace operation failed: #{error.message}"
      1
    end

    def run_detached_stop(arguments, state_directory)
      Workspaces.run_detached_stop(arguments, module_path: __FILE__, entry_point: 'Archon::WorkspacesHerdr.run_workspaces_herdr',
        log: File.join(state_directory, 'workspaces-herdr-stop.log'))
    end
  end
end
