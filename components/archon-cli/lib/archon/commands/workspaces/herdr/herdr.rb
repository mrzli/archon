require 'digest'
require_relative '../shared'
require_relative '../../../shared/herdr'

module Archon
  module WorkspacesHerdr
    extend self
    SESSION = 'archon'

    def kill_all_sessions(capture, state_path:)
      sessions = Herdr.request(SESSION, %w[session list --json], capture).fetch('sessions')
      status = 0
      reset_ids = sessions.none? { |session| session.fetch('name') == SESSION }
      sessions.each do |session|
        name = session.fetch('name')
        begin
          Herdr.request(name, ['session', 'stop', name, '--json'], capture) if session.fetch('running')
          if session.fetch('default')
            # Herdr cannot delete the default session: it shares the config directory.
            %w[session.json session-history.json].each do |file|
              File.unlink(File.join(session.fetch('session_dir'), file))
            rescue Errno::ENOENT
              next
            end
          else
            Herdr.request(name, ['session', 'delete', name, '--json'], capture)
          end
          reset_ids = true if name == SESSION
        rescue StandardError => error
          warn error.message
          status = 1
        end
      end
      if reset_ids && File.exist?(state_path)
        selection = WorkspaceProjects.load_selection(state_path)
        selection.delete('workspace_ids')
        WorkspaceProjects.save_selection(state_path, selection)
      end
      status
    end

    def session_running?(capture)
      sessions = Herdr.request(SESSION, %w[session list --json], capture).fetch('sessions')
      sessions.any? { |session| session.fetch('name') == SESSION && session.fetch('running') }
    end

    # A stopping server still lists its session as running but refuses requests until it exits.
    def shutting_down?(capture)
      result = capture.call('herdr', ['--session', SESSION, 'workspace', 'list'])
      result[:status] != 0 && result[:output].include?('"server_unavailable"')
    end

    def wait_for_shutdown(capture, timeout: 10)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      while session_running?(capture)
        raise "Herdr session #{SESSION} is still shutting down; try again shortly" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.05
      end
    end

    def stop_session(capture)
      return unless session_running?(capture)
      Herdr.request(SESSION, ['session', 'stop', SESSION, '--json'], capture) unless shutting_down?(capture)
      wait_for_shutdown(capture)
    end

    # Says whether it started the session.
    def ensure_server(capture, state_directory, start_server)
      wait_for_shutdown(capture) if session_running?(capture) && shutting_down?(capture)
      return false if session_running?(capture)
      start_server.call(capture, state_directory)
      true
    end

    def start_server(capture, state_directory)
      FileUtils.mkdir_p(state_directory)
      log = File.join(state_directory, 'workspaces-herdr-server.log')
      File.open(log, File::WRONLY | File::CREAT | File::APPEND, 0o600) do |output|
        # The server outlives the SSH login that may have started it, so with the login's
        # variables its panes would show the prompt's SSH badge at the wrong time.
        # SSH_AUTH_SOCK stays, because Git and SSH use it.
        environment = %w[HERDR_ENV HERDR_SOCKET_PATH HERDR_WORKSPACE_ID HERDR_TAB_ID HERDR_PANE_ID
                         SSH_CONNECTION SSH_CLIENT SSH_TTY]
          .to_h { |key| [key, nil] }
        pid = Process.spawn(environment, 'setsid', 'herdr', '--session', SESSION, 'server',
                            in: File::NULL, out: output, err: output)
        waiter = Process.detach(pid)
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
        loop do
          return if session_running?(capture)
          if (waiter.join(0) && !waiter.value.success?) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
            raise "Herdr session #{SESSION} did not start; see #{log}"
          end
          sleep 0.05
        end
      end
    end

    # session is an internal key; Herdr labels workspaces by folder name and Archon finds them by saved ID.
    def project_definitions(projects)
      projects.map do |directory|
        name = File.basename(directory).gsub(/[^a-zA-Z0-9_-]/, '-')
        { session: "archon-#{name}-#{Digest::SHA256.hexdigest(directory)[0, 12]}", directory: directory, label: File.basename(directory) }
      end
    end

    def saved_workspace_ids(selection, state_path)
      workspace_ids = selection.fetch('workspace_ids', {})
      unless workspace_ids.is_a?(Hash) && workspace_ids.all? { |path, id| path.is_a?(String) && id.is_a?(String) }
        raise "Invalid saved Herdr workspace IDs: #{state_path}"
      end
      workspace_ids
    end

    def session_request(capture)
      ->(arguments) { Herdr.request(SESSION, arguments, capture) }
    end

    # Start syncs workspaces whose remembered IDs the running session still lists.
    # caller_workspace_id is the Herdr workspace that runs start, if any.
    def sync_herdr(state_path:, state_directory:, capture:, run:, start_server:, ai:, caller_workspace_id:)
      request = session_request(capture)
      {
        resource_label: 'Herdr workspace',
        open_projects: lambda {
          next nil unless session_running?(capture) && !shutting_down?(capture)
          labels = request.call(%w[workspace list]).fetch('workspaces')
                          .to_h { |workspace| workspace.values_at('workspace_id', 'label') }
          saved_workspace_ids(WorkspaceProjects.load_selection(state_path), state_path).filter_map do |directory, id|
            next unless labels.key?(id)
            # A remembered ID for a deleted folder may now belong to a workspace that Archon did
            # not create, so such an entry counts only while it keeps the folder's label.
            next if !File.directory?(directory) && labels[id] != File.basename(directory)
            { directory: directory, workspace_id: id }
          end
        },
        definitions: method(:project_definitions),
        # Launching the session restores its saved workspaces.
        prepare: -> { ensure_server(capture, state_directory, start_server) },
        stop_launched: -> { stop_session(capture) },
        create_backend: -> { create_herdr(state_path: state_path, capture: capture, run: run, ai: ai) },
        close_project: ->(entry) { close_workspace(entry, request, state_path) },
        hosts_caller: ->(entry) { !caller_workspace_id.nil? && entry.fetch(:workspace_id) == caller_workspace_id }
      }
    end

    # Forgets the workspace before closing it, because closing the workspace that runs
    # this command ends this process, and remembers it again if the close fails. A close
    # that took effect but reported a failure leaves a stale ID, which is ignored once
    # the session no longer lists it.
    def close_workspace(entry, request, state_path)
      directory, id = entry.values_at(:directory, :workspace_id)
      update_workspace_ids(state_path) { |ids| ids.reject { |saved, _| saved == directory } }
      begin
        request.call(['workspace', 'close', id])
      rescue StandardError => error
        warn error.message
        update_workspace_ids(state_path) { |ids| ids.merge(directory => id) }
        return false
      end
      true
    end

    def update_workspace_ids(state_path)
      selection = WorkspaceProjects.load_selection(state_path)
      ids = yield saved_workspace_ids(selection, state_path)
      WorkspaceProjects.save_selection(state_path, selection.merge('workspace_ids' => ids))
    end

    def create_herdr(state_path:, capture:, run:, ai:)
      request = session_request(capture)
      selection = WorkspaceProjects.load_selection(state_path)
      workspace_ids = saved_workspace_ids(selection, state_path)
      remember_workspace = lambda do |definition, workspace|
        id = workspace.fetch('workspace_id')
        # A fresh session reuses IDs, so another project's entry for this ID is stale.
        ids = workspace_ids.reject { |_, saved_id| saved_id == id }.merge(definition[:directory] => id)
        WorkspaceProjects.save_selection(state_path, selection.merge('workspace_ids' => ids))
        workspace_ids.replace(ids)
      end
      workspaces = request.call(%w[workspace list]).fetch('workspaces')
      find_workspace = lambda do |definition|
        id = workspace_ids[definition[:directory]]
        workspace = workspaces.find { |item| item.fetch('workspace_id') == id }
        if workspace && workspace.fetch('label') != definition[:label]
          request.call(['workspace', 'rename', workspace.fetch('workspace_id'), definition[:label]])
          workspace['label'] = definition[:label]
        end
        workspace
      end
      {
        resource_label: 'Herdr workspace',
        has_session: ->(definition) { !find_workspace.call(definition).nil? },
        start_existing_session: ->(definition) {
          start_existing_tools(find_workspace.call(definition).fetch('workspace_id'), request)
        },
        create_project_session: ->(definition) {
          result = create_workspace(definition, Workspaces.project_tabs(ai: ai), request) do |workspace|
            remember_workspace.call(definition, workspace)
          end
          workspaces << result[:workspace] if result[:workspace]
          result
        },
        attach_session: ->(definition) {
          workspace = find_workspace.call(definition)
          request.call(['workspace', 'focus', workspace.fetch('workspace_id')])
          run.call('herdr', ['--session', SESSION])
        }
      }
    end

    def start_existing_tools(workspace_id, request)
      tabs = request.call(['tab', 'list', '--workspace', workspace_id]).fetch('tabs')
      panes = request.call(['pane', 'list', '--workspace', workspace_id]).fetch('panes')
      panes.each do |pane|
        tab = tabs.find { |item| item.fetch('tab_id') == pane.fetch('tab_id') }
        next unless tab && tab.fetch('pane_count') == 1
        command = Workspaces::AI_COMMANDS[tab.fetch('label')]
        # Native agent restores can be pending before a client attaches.
        next unless command && !pane['agent']
        pane_id = pane.fetch('pane_id')
        info = request.call(['pane', 'process-info', '--pane', pane_id]).fetch('process_info')
        next unless Herdr.idle_shell?(info)
        request.call(['pane', 'run', pane_id, command])
      end
      { status: 0 }
    rescue StandardError => error
      warn error.message
      { status: 1 }
    end

    def create_workspace(definition, tabs, request)
      workspace_id = nil
      begin
        created = request.call(['workspace', 'create', '--cwd', definition[:directory], '--label', definition[:label], '--no-focus'])
        workspace = created.fetch('workspace')
        workspace_id = workspace.fetch('workspace_id')
        first_tab = created.fetch('tab').fetch('tab_id')
        request.call(['tab', 'rename', first_tab, tabs.first[:name]])
        tabs.each_with_index do |tab, index|
          created_tab = if index.zero?
                          created
                        else
                          request.call(['tab', 'create', '--workspace', workspace_id, '--cwd', definition[:directory], '--label', tab[:name], '--no-focus'])
                        end
          request.call(['pane', 'run', created_tab.fetch('root_pane').fetch('pane_id'), tab[:command]]) if tab[:command]
        end
        yield workspace if block_given?
        { status: 0, workspace: workspace }
      rescue StandardError => error
        warn error.message
        return { status: 1 } unless workspace_id
        begin
          request.call(['workspace', 'close', workspace_id])
          { status: 1, cleanup_status: 0 }
        rescue StandardError => cleanup_error
          warn cleanup_error.message
          { status: 1, cleanup_status: 1 }
        end
      end
    end
  end
end
