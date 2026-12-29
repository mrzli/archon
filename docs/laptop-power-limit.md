# The laptop's processor power limit

The Lenovo Legion Pro 7 (Core Ultra 9 275HX) starts with its processor held to 30 W, which `thermald` only raises to 45 W for long load. Heavy work takes about twice as long as it needs to. On this model only, setup:

- Installs a udev rule, `/etc/udev/rules.d/90-archon-laptop-power-limit.rules`, which sets 90 W for long load and 120 W for short bursts at every start.
- Disables and stops `thermald`, which lowers the limits again. It stays installed.
- Applies the rule again when the current limits differ from its values, and warns when that does not help.

The processor's own overheating protection stays on without `thermald`.

## Why these limits

Measured on 2026-12-29 on mains power, running `bin/dev check` in clones of one project. The limits are long load / short bursts.

| Limits | One check | Five at once, median | Mean / max temperature with five |
| --- | --- | --- | --- |
| 45 / 30 W, as found | 21.2 s | 104 s | 67 / 76 °C |
| 90 / 120 W | 11.8 s | 53 s | 79 / 104 °C |
| 120 / 160 W | 12.0 s | 54 s | 87 / 103 °C |
| 165 / 210 W | 12.1 s | 52 s | 88 / 104 °C |

Higher limits were no faster and ran hotter or louder.

## Check the limits

```bash
cat /sys/class/powercap/intel-rapl-mmio:0/constraint_{0,1}_power_limit_uw
systemctl is-enabled thermald
```

The limits are in microwatts, so expect `90000000` and `120000000`, and `disabled` for `thermald`. The firmware has limits of its own, and the lower of the two applies.

## Undo

Remove the `configure_laptop_power_limit` call from `setup/setup.rb`, or the next setup run applies the change again. Then run:

```bash
sudo rm /etc/udev/rules.d/90-archon-laptop-power-limit.rules
sudo udevadm control --reload
sudo systemctl enable thermald
reboot
```
