require_relative 'setup'

$stdout.sync = true

def main
  setup(product_version_file: '/sys/class/dmi/id/product_version', udev_rules_dir: '/etc/udev/rules.d',
        systemd_unit_dir: '/etc/systemd/system',
        powercap_zone: '/sys/class/powercap/intel-rapl-mmio:0',
        charger_online_file: '/sys/class/power_supply/ADP0/online')
rescue StandardError => error
  warn error.message
  exit 1
end

main
