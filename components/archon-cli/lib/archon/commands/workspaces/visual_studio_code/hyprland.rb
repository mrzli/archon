module Archon
  module VisualStudioCode
    def checked_process(run, command, arguments)
      result = run.call(command, arguments)
      raise result[:error] if result[:error]
      if result[:signal] || result[:status] != 0
        detail = Shared.single_line([result[:stderr], result[:stdout]].compact.reject(&:empty?).join("\n"))
        raise "#{command} #{arguments.join(' ')} failed (#{result[:signal] || result[:status]}): #{detail}"
      end
      result.fetch(:stdout)
    end

    def hypr_evaluate(run, label, expression)
      output = checked_process(run, 'hyprctl', ['dispatch', expression]).strip
      raise "#{label}: #{output}" unless output == 'ok'
    end

    def hypr_dispatch(run, dispatcher, **arguments)
      fields = arguments.map { |key, value| "#{key} = #{JSON.generate(value)}" }.join(', ')
      hypr_evaluate(run, "Hyprland #{dispatcher}", "hl.dsp.#{dispatcher}({ #{fields} })")
    end

    def hypr_clients(run)
      JSON.parse(checked_process(run, 'hyprctl', %w[-j clients]))
    end

    # Omarchy's per-monitor workspace helper is undocumented, and relying on it is an
    # accepted choice. Its source is Omarchy's default/hypr/monitor-workspaces.lua.
    # This code relies on exactly this:
    #
    # - `hyprctl dispatch` evaluates `o.workspaces.move_window(slot, false)` and
    #   answers ok.
    # - It moves the active window to that slot of the focused monitor without
    #   following it. It does nothing and still answers ok when there is no active
    #   window, so the result is read back from Hyprland.
    # - Slots run from 1 to 10, so slot 10 is passed as 10, never as the key 0.
    def move_active_window_to_slot(run, slot)
      hypr_evaluate(run, 'Omarchy workspace helper move_window', "o.workspaces.move_window(#{slot}, false)")
    end

    # The name of the workspace that holds the window, or nil when the window is gone.
    # Every workspace has a name, unlike an ID: Hyprland 0.57 reports a null ID for a
    # named workspace. The wiki documents no hyprctl JSON fields, so this assumes the JSON
    # mirrors the Lua workspace object in Hyprland's shipped stubs
    # (/usr/share/hypr/stubs/hl.meta.lua, HL.Workspace), which types name as string.
    def window_workspace(run, address)
      hypr_clients(run).find { |client| client.fetch('address') == address }&.dig('workspace', 'name')
    end

    # The first window moved settles which workspace the slot is. Hyprland moves a
    # group as a whole, so the other windows of a group are already there. A window
    # closed during the launch is skipped, and one that fails does not strand the
    # rest, so every failure is raised together at the end.
    def move_windows_to_slot(run, addresses, slot)
      target = nil
      errors = []
      addresses.each do |address|
        current = window_workspace(run, address)
        next if current.nil? || (target && current == target)

        # move_window takes the active window, and focusing a window also makes its
        # monitor the focused one. These are two processes, so a focus change in
        # between, such as from the mouse, would move another window. The read-back
        # then reports this window, but the other one has moved.
        hypr_dispatch(run, 'focus', window: "address:#{address}")
        move_active_window_to_slot(run, slot)
        moved = window_workspace(run, address)
        unless moved && moved != current && (target.nil? || moved == target)
          raise "Omarchy workspace helper move_window did not move VS Code window #{address} to slot #{slot}; it is on workspace #{moved.inspect}."
        end

        target = moved
      rescue StandardError => error
        errors << error.message
      end
      raise errors.join(' ') unless errors.empty?
    end

    def code_window?(client)
      client.fetch('class') == 'com.microsoft.VSCode'
    end

    # The static tag that marks the windows Archon opened. Hyprland documents static tags
    # (added with window.tag and a + prefix) and lists them in the clients' tags.
    WINDOW_TAG = 'archon-vsc'

    # The saved windows that are still Archon's, as { directory:, address: } in saved
    # order. The tag dies with its window, so a window that later reuses an address, or
    # any window after a new login, does not count.
    def tracked_windows(windows, clients)
      windows.filter_map do |directory, address|
        client = clients.find { |candidate| candidate.fetch('address') == address }
        next unless client && code_window?(client) && client.fetch('tags').include?(WINDOW_TAG)

        { directory: directory, address: address }
      end
    end

    # Sends normal close requests, so VS Code can still ask about unsaved files, and
    # waits for the windows to go. Returns the addresses still open after the timeout.
    def close_windows(run, addresses, timeout:)
      addresses.each { |address| hypr_dispatch(run, 'window.close', window: "address:#{address}") }
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      loop do
        remaining = hypr_clients(run).map { |client| client.fetch('address') } & addresses
        return remaining if remaining.empty? || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.1
      end
    end

    def stop_windows(run:, timeout:)
      addresses = hypr_clients(run).select { |client| code_window?(client) }
                                  .map { |client| client.fetch('address') }
      return 0 if addresses.empty?
      unless close_windows(run, addresses, timeout: timeout).empty?
        raise 'VS Code did not finish closing. Check for a shutdown confirmation or an unresponsive window.'
      end
      addresses.length
    end

    # The group that holds the given window, in tab order, and its workspace. A window
    # outside a group becomes a group of its own, so new windows can join it as tabs.
    def window_group(run, address)
      client = hypr_clients(run).find { |window| window.fetch('address') == address }
      raise "VS Code window #{address} closed before new windows could join it." unless client
      grouped = client.fetch('grouped')
      if grouped.empty?
        hypr_dispatch(run, 'group.toggle', window: "address:#{address}")
        grouped = hypr_clients(run).find { |window| window.fetch('address') == address }&.fetch('grouped')
        raise "Hyprland could not make a group of VS Code window #{address}." unless grouped == [address]
      end
      { addresses: grouped, workspace: workspace_selector(client.fetch('workspace')) }
    end

    # Selects a workspace in the forms Hyprland's selector documentation
    # (wiki.hypr.land/configuring/selectors, "Workspaces") lists: a numbered workspace by
    # its ID, which stays unambiguous after a rename, and any other by its bare name, which
    # for a special workspace already carries the special: prefix. A named workspace has
    # no ID.
    def workspace_selector(workspace)
      id = workspace['id']
      id&.positive? ? id.to_s : workspace.fetch('name')
    end

    # Opens each project in a new window, tags it, reports it to track, and adds it as the
    # last tab of one group. target is { slot: } for a new group on that slot of the
    # focused monitor, or { anchor: } to extend the group of that window wherever it is.
    def launch_projects(projects, run:, target:, track:, timeout:)
      original = workspace_selector(JSON.parse(checked_process(run, 'hyprctl', %w[-j activeworkspace])))
      group = target.key?(:anchor) ? window_group(run, target.fetch(:anchor)) : nil
      # Focusing a bare name that no workspace has yet creates a named workspace with it,
      # as observed on Hyprland 0.57; the selector documentation does not say so.
      workspace = group ? group.fetch(:workspace) : "archon-vsc-#{Process.pid}"
      existing = group ? group.fetch(:addresses) : []
      opened = existing.dup
      restore = lambda do
        added = opened - existing
        move_windows_to_slot(run, added, target.fetch(:slot)) unless group
        present = hypr_clients(run).map { |client| client.fetch('address') }
        first = added.find { |address| present.include?(address) }
        if first
          hypr_dispatch(run, 'focus', window: "address:#{first}")
        else
          hypr_dispatch(run, 'focus', workspace: original)
        end
      end
      begin
        projects.each do |project|
          before = hypr_clients(run).map { |client| client.fetch('address') }
          hypr_dispatch(run, 'focus', workspace: workspace) unless group
          # Hyprland adds a new window to the focused group, after the focused tab.
          hypr_dispatch(run, 'focus', window: "address:#{opened.last}") unless opened.empty?
          checked_process(run, 'code', ['--new-window', project])
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
          loop do
            clients = hypr_clients(run)
            client = clients.find do |candidate|
              code_window?(candidate) && !before.include?(candidate.fetch('address'))
            end
            if client
              opened << client.fetch('address')
              hypr_dispatch(run, 'window.tag', tag: "+#{WINDOW_TAG}", window: "address:#{opened.last}")
              track.call(project, opened.last)
              hypr_dispatch(run, 'window.move', workspace: workspace, window: "address:#{opened.last}", follow: false)
              hypr_dispatch(run, 'window.float', window: "address:#{opened.last}", action: 'disable')
              group_window(run, opened)
              break
            end
            raise "Timed out waiting for VS Code: #{project}" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
            sleep 0.1
          end
        end
      rescue StandardError, Interrupt => error
        # Report a failed cleanup without hiding the error that interrupted the launch.
        begin
          restore.call
        rescue StandardError => cleanup_error
          warn "Could not restore VS Code windows: #{cleanup_error.message}"
        end
        raise error
      end
      restore.call
    end

    def group_window(run, opened)
      assemble_group(run, opened)
    rescue StandardError
      raise if (opened - hypr_clients(run).map { |client| client.fetch('address') }).empty?

      raise 'A VS Code window closed while its group was being assembled.'
    end

    def assemble_group(run, opened)
      hypr_dispatch(run, 'focus', window: "address:#{opened.last}")
      clients = hypr_clients(run)
      client = clients.find { |window| window['address'] == opened.last }
      if opened.length == 1
        hypr_dispatch(run, 'group.toggle', window: "address:#{opened.last}") if client.fetch('grouped').empty?
      elsif !client.fetch('grouped').include?(opened.first)
        target = clients.find { |window| window['address'] == opened.first }
        dx, dy = target.fetch('at').zip(client.fetch('at')).map { |a, b| a - b }
        direction = dx.abs >= dy.abs ? (dx < 0 ? 'l' : 'r') : (dy < 0 ? 'u' : 'd')
        hypr_dispatch(run, 'window.move', into_group: direction, window: "address:#{opened.last}")
      end
      grouped = hypr_clients(run).find { |window| window['address'] == opened.first }.fetch('grouped')
      raise 'Hyprland could not group the selected VS Code windows in order. Check group locks and window rules.' unless grouped == opened
    end
  end
end
