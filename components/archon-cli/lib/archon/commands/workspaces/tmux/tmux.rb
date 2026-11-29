require_relative '../shared'

module Archon
  module WorkspacesTmux
    extend self

    def project_definitions(projects)
      definitions = projects.map do |directory|
        { session: File.basename(directory).tr('.:', '--'), directory: directory }
      end
      definitions.group_by { |definition| definition[:session] }.each do |name, matches|
        next if matches.length == 1
        raise "tmux session name #{name.inspect} conflicts between projects: #{matches.map { |item| item[:directory] }.join(', ')}"
      end
      definitions
    end

    def create_tmux(run:, capture:, ai:)
      has_session = lambda do |definition|
        session = definition[:session]
        next false unless run.call('tmux', ['has-session', '-t', "=#{session}"], stdio: :ignore) == 0
        marker = capture.call('tmux', ['show-options', '-qv', '-t', "=#{session}:", '@archon-managed'])
        unless marker[:status] == 0 && marker[:output].strip == '1'
          raise "Refusing to use a session not managed by Archon: #{session}"
        end
        project = capture.call('tmux', ['show-options', '-qv', '-t', "=#{session}:", '@archon-project'])
        unless project[:status] == 0 && project[:output] == definition[:directory]
          raise "tmux session #{session.inspect} belongs to another project; stop it or rename it before continuing."
        end
        true
      end
      {
        resource_label: 'tmux session',
        has_session: has_session,
        create_project_session: ->(definition) { create_project_session(run, definition, ai: ai) },
        attach_session: ->(definition) { run.call('tmux', ['attach-session', '-t', "=#{definition[:session]}"]) }
      }
    end

    # Start syncs the sessions Archon tagged, whatever their names. caller_pane is
    # the tmux pane that runs start, if any.
    def sync_tmux(run:, capture:, ai:, caller_pane:)
      caller_session = nil
      {
        resource_label: 'tmux session',
        open_projects: lambda {
          result = capture.call('tmux', ['list-sessions', '-F', "\#{session_name}\t\#{@archon-managed}\t\#{@archon-project}"])
          if result[:status] != 0
            next nil if absent_server?(result[:output])
            raise "Failed to list tmux sessions: #{result[:output]}"
          end
          result[:output].lines(chomp: true).filter_map do |line|
            session, marker, directory = line.split("\t", 3)
            { directory: directory, session: session } if marker == '1' && !directory.to_s.empty?
          end
        },
        definitions: method(:project_definitions),
        # tmux starts its server with the first session, so nothing is launched here.
        prepare: lambda {
          wait_for_server_exit(capture)
          false
        },
        create_backend: -> { create_tmux(run: run, capture: capture, ai: ai) },
        close_project: ->(entry) { run.call('tmux', ['kill-session', '-t', "=#{entry.fetch(:session)}"]) == 0 },
        hosts_caller: lambda { |entry|
          next false unless caller_pane
          # If the lookup fails, the session closes in the normal order, as without tmux.
          caller_session ||= capture.call('tmux', ['display-message', '-p', '-t', caller_pane, '#{session_name}'])
          caller_session[:status] == 0 && caller_session[:output] == entry.fetch(:session)
        }
      }
    end

    # A server whose last session just closed reports "server exited unexpectedly" while shutting down.
    def absent_server?(output)
      output.match?(/no server running|no sessions|server exited unexpectedly|error connecting .*No such file or directory/)
    end

    # Starting while that server exits would fail, so wait until it is gone.
    def wait_for_server_exit(capture, timeout: 10)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      loop do
        result = capture.call('tmux', ['list-sessions', '-F', '#{session_name}'])
        return unless result[:status] != 0 && result[:output].include?('server exited unexpectedly')
        raise 'tmux server is still shutting down; try again shortly' if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.05
      end
    end

    def kill_server(capture)
      result = capture.call('tmux', ['kill-server'])
      return 0 if result[:status] == 0 || absent_server?(result[:output])
      warn "Failed to kill tmux server: #{result[:output]}"
      1
    end

    def stop_managed_sessions(run:, capture:)
      result = capture.call('tmux', ['list-sessions', '-F', '#{session_name}' + "\t" + '#{@archon-managed}'])
      if result[:status] != 0
        return 0 if absent_server?(result[:output])
        warn "Failed to list tmux sessions: #{result[:output]}"
        return 1
      end
      status = 0
      result[:output].lines(chomp: true).each do |line|
        session, marker = line.split("\t", 2)
        next unless marker == '1'
        next if run.call('tmux', ['kill-session', '-t', "=#{session}"]) == 0
        warn "Failed to stop tmux session: #{session}"
        status = 1
      end
      status
    end

    def create_project_session(run, definition, ai:)
      session, directory = definition.values_at(:session, :directory)
      tabs = Workspaces.project_tabs(ai: ai)
      first_tab = tabs.first[:name]
      if run.call('tmux', ['new-session', '-d', '-s', session, '-c', directory, '-n', first_tab]) != 0
        return { status: 1 }
      end
      operations = [['set-option', '-t', "=#{session}:", '@archon-managed', '1'],
                    ['set-option', '-t', "=#{session}:", '@archon-project', directory]]
      tabs.each_with_index do |tab, index|
        operations << ['new-window', '-t', "=#{session}", '-c', directory, '-n', tab[:name]] unless index.zero?
        operations << ['send-keys', '-t', "=#{session}:#{tab[:name]}", tab[:command], 'Enter'] if tab[:command]
      end
      operations << ['select-window', '-t', "=#{session}:#{first_tab}"]
      operations.each do |arguments|
        if run.call('tmux', arguments) != 0
          return { status: 1, cleanup_status: run.call('tmux', ['kill-session', '-t', "=#{session}"]) }
        end
      end
      { status: 0 }
    end
  end
end
