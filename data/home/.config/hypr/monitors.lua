-- Ignore the monitor panel's saved choices, so this file alone sets every monitor.
omarchy_monitor_panel_settings = false

local monitors = {
  desktop = {
    left = "desc:Dell Inc. DELL P2720DC 81WTK9CD05ES",
    right = "desc:Dell Inc. DELL P2720DC 81WTK9CD0U8S",
  },
  laptop = {
    primary_external = "desc:Dell Inc. DELL U3225QE H7DQ734",
    right_external = "desc:Dell Inc. DELL U3225QE 52XPC34",
  },
}

local function configure_monitor(output, mode, scale, position)
  hl.monitor({ output = output, mode = mode, position = position or "auto", scale = scale })
end

hl.env("GDK_SCALE", "1")
configure_monitor("", "preferred", 1)

hl.monitor({ output = "eDP-2", mode = "preferred", position = "auto", scale = 1.6 })

configure_monitor(monitors.desktop.left, "preferred", 1, "0x0")
configure_monitor(monitors.desktop.right, "preferred", 1, "2560x0")

configure_monitor(monitors.laptop.primary_external, "3840x2160@60", 1.5)
configure_monitor(monitors.laptop.right_external, "3840x2160@60", 1.5)
