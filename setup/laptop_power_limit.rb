require 'fileutils'
require_relative 'helpers'

# This laptop starts with its processor held far below what it can sustain (docs/laptop-power-limit.md).
# The udev rule matches the same model itself.
def configure_laptop_power_limit(repo_root, product_version:, udev_rules_dir:)
  return unless product_version == 'Legion Pro 7 16IAX10H'

  log_step 'Configuring the laptop processor power limit'
  # thermald lowers the limits again, so it stops before the rule applies them.
  disable_thermald
  install_power_limit_rule(repo_root, udev_rules_dir)
end

def disable_thermald
  # Both checks also fail when thermald is not installed.
  enabled = system('systemctl', 'is-enabled', '--quiet', 'thermald.service')
  active = system('systemctl', 'is-active', '--quiet', 'thermald.service')
  run 'sudo', 'systemctl', 'disable', '--now', 'thermald.service' if enabled || active
end

def install_power_limit_rule(repo_root, udev_rules_dir)
  name = '90-archon-laptop-power-limit.rules'
  source = File.join(repo_root, 'data/system/etc/udev/rules.d', name)
  destination = File.join(udev_rules_dir, name)
  if File.file?(destination) && FileUtils.identical?(source, destination)
    log_info 'The power limit rule is already installed; skipping'
    return
  end

  run 'sudo', 'install', '-m', '644', source, destination
  run 'sudo', 'udevadm', 'control', '--reload'
  # Applies the limits now, without a restart.
  run 'sudo', 'udevadm', 'trigger', '--settle', '/sys/class/powercap/intel-rapl-mmio:0'
end
