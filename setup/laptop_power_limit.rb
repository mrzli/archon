require_relative 'helpers'

# This laptop starts with its processor held far below what it can sustain, and does not restore a raised limit
# after running on battery (docs/laptop-power-limit.md). The udev rules match the same model themselves.
# charger_online_file holds 1 while the charger is connected and 0 while it is not.
def configure_laptop_power_limit(repo_root, product_version:, udev_rules_dir:, systemd_unit_dir:, powercap_zone:,
                                 charger_online_file:)
  return unless product_version == 'Legion Pro 7 16IAX10H'

  log_step 'Configuring the laptop processor power limit'
  # thermald lowers the limits again, so it stops before the rules apply them.
  disable_thermald
  apply_power_limit_rules(repo_root, udev_rules_dir, powercap_zone, charger_online_file)
  reapply_limits_after_nvidia_powerd(repo_root, systemd_unit_dir)
end

def disable_thermald
  # Both checks also fail when thermald is not installed.
  enabled = system('systemctl', 'is-enabled', '--quiet', 'thermald.service')
  active = system('systemctl', 'is-active', '--quiet', 'thermald.service')
  run 'sudo', 'systemctl', 'disable', '--now', 'thermald.service' if enabled || active
end

def apply_power_limit_rules(repo_root, udev_rules_dir, powercap_zone, charger_online_file)
  name = '90-archon-laptop-power-limit.rules'
  source = File.join(repo_root, 'data/system/etc/udev/rules.d', name)
  installed = install_system_file(source, File.join(udev_rules_dir, name))

  # The zone and the charger appear with their drivers, and the rules act once both are there.
  devices_present = File.directory?(powercap_zone) && File.file?(charger_online_file)
  limits = power_limits_in_rules(source)
  if installed && (!devices_present || power_limits_set?(powercap_zone, charger_online_file, limits))
    log_info 'The power limit rules are installed and there is nothing to apply; skipping'
    return
  end

  run 'sudo', 'udevadm', 'control', '--reload'
  return unless devices_present

  # Applies the limits now, without a restart.
  run 'sudo', 'udevadm', 'trigger', '--settle', powercap_zone
  return if power_limits_set?(powercap_zone, charger_online_file, limits)

  # udev only logs a rule that does not match or a write that fails.
  warn 'The power limits are still not set. See docs/laptop-power-limit.md to check them.'
end

# nvidia-powerd changes the limit for long load after it starts, so a systemd drop-in applies the rules again after
# every start. It takes effect from the service's next start, which setup leaves to the next restart of the laptop.
def reapply_limits_after_nvidia_powerd(repo_root, systemd_unit_dir)
  output = capture('systemctl', 'show', '--property=LoadState,DropInPaths,NeedDaemonReload', 'nvidia-powerd.service')
  service = output.lines(chomp: true).to_h { |line| line.split('=', 2) }
  if service.fetch('LoadState') != 'loaded'
    log_info 'nvidia-powerd is not installed or cannot start; skipping its drop-in'
    return
  end

  name = 'nvidia-powerd.service.d/10-archon-laptop-power-limit.conf'
  destination = File.join(systemd_unit_dir, name)
  installed = install_system_file(File.join(repo_root, 'data/system/etc/systemd/system', name), destination)
  # An earlier run may have stopped between installing the drop-in and loading it.
  loaded = service.fetch('DropInPaths').split.include?(destination) && service.fetch('NeedDaemonReload') == 'no'
  run 'sudo', 'systemctl', 'daemon-reload' unless installed && loaded
end

# The attributes the rules write and their values, by the charger state each rule matches, so that the rule file is
# the one place that states them: { '1' => { attribute => value }, '0' => { attribute => value } }.
def power_limits_in_rules(rules_file)
  rules = File.read(rules_file).gsub(/\\\n\s*/, '').lines.grep(/ATTR\{\w+\}="/)
  rules.to_h { |rule| [rule[%r{ -qx ([01]) \S+/online"}, 1], rule.scan(/ATTR\{(\w+)\}="(\d+)"/).to_h] }
end

# Reads the charger's state each time, because it can change while setup runs.
def power_limits_set?(powercap_zone, charger_online_file, limits)
  limits.fetch(File.read(charger_online_file).strip).all? do |attribute, value|
    File.read(File.join(powercap_zone, attribute)).strip == value
  end
end
