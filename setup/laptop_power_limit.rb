require 'fileutils'
require_relative 'helpers'

# This laptop starts with its processor held far below what it can sustain (docs/laptop-power-limit.md).
# The udev rule matches the same model itself.
def configure_laptop_power_limit(repo_root, product_version:, udev_rules_dir:, powercap_zone:)
  return unless product_version == 'Legion Pro 7 16IAX10H'

  log_step 'Configuring the laptop processor power limit'
  # thermald lowers the limits again, so it stops before the rule applies them.
  disable_thermald
  apply_power_limit_rule(repo_root, udev_rules_dir, powercap_zone)
end

def disable_thermald
  # Both checks also fail when thermald is not installed.
  enabled = system('systemctl', 'is-enabled', '--quiet', 'thermald.service')
  active = system('systemctl', 'is-active', '--quiet', 'thermald.service')
  run 'sudo', 'systemctl', 'disable', '--now', 'thermald.service' if enabled || active
end

def apply_power_limit_rule(repo_root, udev_rules_dir, powercap_zone)
  name = '90-archon-laptop-power-limit.rules'
  source = File.join(repo_root, 'data/system/etc/udev/rules.d', name)
  destination = File.join(udev_rules_dir, name)
  installed = File.file?(destination) && FileUtils.identical?(source, destination)
  run 'sudo', 'install', '-m', '644', source, destination unless installed

  # The zone appears with its driver, and the rule acts then.
  zone_present = File.directory?(powercap_zone)
  limits = power_limits_in_rule(source)
  if installed && (!zone_present || power_limits_set?(powercap_zone, limits))
    log_info 'The power limit rule is installed and there is nothing to apply; skipping'
    return
  end

  run 'sudo', 'udevadm', 'control', '--reload'
  return unless zone_present

  # Applies the limits now, without a restart.
  run 'sudo', 'udevadm', 'trigger', '--settle', powercap_zone
  return if power_limits_set?(powercap_zone, limits)

  # udev only logs a rule that does not match or a write that fails.
  warn 'The power limits are still not set. See docs/laptop-power-limit.md to check them.'
end

# The attributes the rule writes and their values, so that the rule is the one place that states them.
def power_limits_in_rule(rule_file)
  File.read(rule_file).scan(/ATTR\{(\w+)\}="(\d+)"/).to_h
end

def power_limits_set?(powercap_zone, limits)
  limits.all? { |attribute, value| File.read(File.join(powercap_zone, attribute)).strip == value }
end
