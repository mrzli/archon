require_relative '../../../shared/process'
require_relative '../project_selection'
require_relative '../shared'
require_relative 'hyprland'

module Archon
  module VisualStudioCode
    extend self

    HELP = <<~TEXT.chomp.freeze
      Usage: archon workspaces visual-studio-code <start|stop>
             archon w vsc <start|stop>

      start  Open a Hyprland tabbed group of projects. With no group open, choose a
             workspace on the focused monitor and projects. With a group open, choose
             which projects have a window in it: newly checked projects join it, and
             unchecked ones close after you confirm
      stop   Close ALL VS Code windows in the current Hyprland session

      Start requires an interactive terminal, and hyprctl and code on PATH.
      A new group also requires Omarchy's per-monitor workspaces.
      Only windows that start opened are shown or closed by start.
      Projects are direct directories in ~/projects/cloned, ~/projects/personal, and ~/projects/personal/<owner>.
      Workspace and project selections are remembered for the next start.
      j/k or Up/Down: navigate. Space: toggle. Enter: accept. Esc or Ctrl+C: cancel.
      Workspace digits 1-9 and 0 (workspace 10) select that workspace of the focused monitor; Enter accepts it.
    TEXT

    # How long to wait for a new window to appear and for closed windows to go.
    TIMEOUT = 30

    ACTIONS = %w[start stop].freeze

    def run_visual_studio_code(arguments, home: Dir.home, state_home: ENV['XDG_STATE_HOME'],
                               run: Shared.method(:run_process), picker: WorkspaceProjects.method(:pick_projects),
                               confirm: Workspaces.method(:confirm_closing), launch: method(:launch_projects))
      help = [%w[help], %w[-h], %w[--help]] +
             ACTIONS.flat_map { |action| [['help', action], [action, '-h'], [action, '--help']] }
      if help.include?(arguments)
        puts HELP
        return 0
      end
      unless arguments.length == 1 && ACTIONS.include?(arguments.first)
        warn "Expected start or stop.\n\n#{HELP}"
        return 2
      end
      state_path = WorkspaceProjects.selection_path('visual-studio-code', home: home, state_home: state_home)
      case arguments.first
      when 'start'
        start_windows(state_path, home: home, run: run, picker: picker, confirm: confirm, launch: launch, timeout: TIMEOUT)
      else stop_all_windows(state_path, run: run)
      end
    rescue Interrupt
      puts 'Cancelled.'
      130
    rescue StandardError => error
      warn "VS Code operation failed: #{error.message}"
      1
    end

    # Opens a new group when no tracked window is open. Otherwise reconciles the windows
    # Archon opened with a fresh checklist.
    def start_windows(state_path, home:, run:, picker:, confirm:, launch:, timeout:)
      state = load_state(state_path)
      windows = state.fetch('windows')
      open = windows.empty? ? [] : tracked_windows(windows, hypr_clients(run))
      if open.empty?
        start_group(state_path, state, home: home, run: run, picker: picker, launch: launch, timeout: timeout)
      else
        sync_group(state_path, open, home: home, run: run, picker: picker, confirm: confirm, launch: launch, timeout: timeout)
      end
    end

    def start_group(state_path, state, home:, run:, picker:, launch:, timeout:)
      projects = WorkspaceProjects.discover_projects(home)
      return 0 if Workspaces.no_projects?(projects)
      selection = picker.call(projects, state.slice('workspace', 'projects'), home: home, missing: [], workspace: true)
      unless selection
        puts 'Cancelled.'
        return 0
      end
      WorkspaceProjects.save_selection(state_path, state.merge(selection).merge('windows' => {}))
      selected = selection.fetch('projects')
      if selected.empty?
        puts 'No projects selected.'
        return 0
      end
      launch.call(selected, run: run, target: { slot: selection.fetch('workspace') }, track: tracker(state_path), timeout: timeout)
      puts "Opened #{count_label(selected.length)} in workspace #{selection.fetch('workspace')}."
      0
    end

    # Reconciles the open windows with a fresh checklist. The open set is saved
    # afterwards, also when opening or closing a window fails.
    def sync_group(state_path, open, home:, run:, picker:, confirm:, launch:, timeout:)
      choice = Workspaces.choose_sync(open, saved: [], home: home, picker: picker)
      return choice.fetch(:status) if choice.key?(:status)
      closing = choice.fetch(:closing)
      return 0 unless Workspaces.confirm_close(closing, confirm: confirm, home: home)
      status = 0
      opening = choice.fetch(:wanted) - choice.fetch(:open_directories)
      unless opening.empty?
        # New tabs join a group that stays open where possible.
        anchor = ((open - closing).first || open.first).fetch(:address)
        begin
          launch.call(opening, run: run, target: { anchor: anchor }, track: tracker(state_path), timeout: timeout)
          puts "Added #{count_label(opening.length)} to the open group."
        rescue StandardError => error
          warn "Failed to open VS Code windows: #{error.message}"
          status = 1
        end
      end
      unless closing.empty?
        # Closing the window whose terminal runs this command ends it, so the expected
        # result is saved first and replaced by the actual one after the wait.
        save_open_windows(state_path, choice.fetch(:projects), run, closing: closing)
        remaining = close_windows(run, closing.map { |entry| entry.fetch(:address) }, timeout: timeout)
        closing.each do |entry|
          label = Workspaces.project_label(entry.fetch(:directory), home)
          if remaining.include?(entry.fetch(:address))
            warn "Still open after #{timeout} seconds: #{label}. Check for a shutdown confirmation or an unresponsive window."
          else
            puts "Closed #{label}"
          end
        end
        status = 1 unless remaining.empty?
      end
      save_open_windows(state_path, choice.fetch(:projects), run, closing: [])
      status
    end

    # Saves the tracked windows that are open, and their projects less those about to
    # close, in checklist order, as the selection. Closing windows stay tracked until
    # they are gone.
    def save_open_windows(state_path, projects, run, closing:)
      state = load_state(state_path)
      still_open = tracked_windows(state.fetch('windows'), hypr_clients(run))
      directories = (still_open - closing).map { |entry| entry.fetch(:directory) }
      WorkspaceProjects.save_selection(state_path, state.merge('projects' => projects.select { |project| directories.include?(project) },
                                                               'windows' => window_map(still_open)))
    end

    def stop_all_windows(state_path, run:)
      # An invalid saved file is reported before anything closes.
      load_state(state_path) if File.exist?(state_path)
      error = nil
      begin
        count = stop_windows(run: run, timeout: TIMEOUT)
      rescue StandardError => error
      end
      begin
        forget_closed_windows(state_path, run)
      rescue StandardError => forget_error
        raise unless error
        warn "Could not update the saved VS Code windows: #{forget_error.message}"
      end
      raise error if error
      puts(count > 0 ? 'Closed all VS Code windows.' : 'No VS Code windows running.')
      0
    end

    def forget_closed_windows(state_path, run)
      return unless File.exist?(state_path)
      state = load_state(state_path)
      windows = window_map(tracked_windows(state.fetch('windows'), hypr_clients(run)))
      WorkspaceProjects.save_selection(state_path, state.merge('windows' => windows)) unless windows == state.fetch('windows')
    end

    # Saves each window as soon as it opens, so a launch that fails later keeps it tracked.
    def tracker(state_path)
      lambda do |project, address|
        state = load_state(state_path)
        WorkspaceProjects.save_selection(state_path, state.merge('windows' => state.fetch('windows').merge(project => address)))
      end
    end

    def count_label(count)
      count == 1 ? '1 project' : "#{count} projects"
    end

    def window_map(entries)
      entries.to_h { |entry| [entry.fetch(:directory), entry.fetch(:address)] }
    end

    # The saved selection plus the Hyprland address of each window Archon opened, by project.
    def load_state(path)
      state = WorkspaceProjects.load_selection(path, workspace: true)
      windows = state.fetch('windows', {})
      unless windows.is_a?(Hash) && windows.all? { |project, address| address.is_a?(String) && address.match?(/\A0x\h+\z/) }
        raise "Invalid saved selection: #{path}"
      end
      state.merge('windows' => windows)
    end
  end
end
