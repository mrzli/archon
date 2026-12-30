# The laptop's processor power limit

The Lenovo Legion Pro 7 (Core Ultra 9 275HX) starts with its processor held to 30 W, which `thermald` only raises to 45 W for long load. Heavy work takes about twice as long as it needs to. On this model only, setup:

- Installs udev rules, `/etc/udev/rules.d/90-archon-laptop-power-limit.rules`, which set the limits below when the laptop starts and right after the charger is connected or disconnected.
- Disables and stops `thermald`, which lowers the limits again. It stays installed.
- Applies the rules again when the current limits differ from the ones for the current power source, and warns when that does not help. When they match, it needs no password for this.

| Power source | Long load | Short bursts |
| --- | --- | --- |
| Plugged in | 90 W | 120 W |
| Battery | 35 W | 60 W |

On battery, the limit for long load does not always stay at 35 W. After a start on battery or after graphics load, it can be up to 45 W ([After nvidia-powerd changes it](#after-nvidia-powerd-changes-it)).

Plugged in means that `ADP0`, the laptop's own charger connection, is online. Whether it is also online when charging over USB-C has not been checked.

The processor's own overheating protection stays on without `thermald`.

## Why these limits

### Plugged in

Measured on 2026-12-29 on mains power, running `bin/dev check` in clones of one project. The limits are long load / short bursts.

| Limits | One check | Five at once, median | Mean / max temperature with five |
| --- | --- | --- | --- |
| 45 / 30 W, as found | 21.2 s | 104 s | 67 / 76 °C |
| 90 / 120 W | 11.8 s | 53 s | 79 / 104 °C |
| 120 / 160 W | 12.0 s | 54 s | 87 / 103 °C |
| 165 / 210 W | 12.1 s | 52 s | 88 / 104 °C |

Higher limits were no faster and ran hotter or louder.

### On battery

The lower limits save battery. 35 W is what the laptop drops to by itself: on 2026-12-30, the long load limit fell from 90 W to 35 W about half a minute after unplugging, while the one for short bursts stayed at 120 W. It was still 35 W five minutes after plugging in again, so the rules restore the higher limits. What lowers it is not known.

60 W for short bursts is an estimate, not a measurement.

The power saver profile does not change these limits. They stayed at 35 W and 60 W for the 40 seconds watched.

### After nvidia-powerd changes it

`nvidia-powerd` is NVIDIA's service that shifts power between the processor and the graphics card. Omarchy enables it, and setup leaves it enabled. Measured on 2026-12-30, with a Blender render as the graphics load:

| Power source | When | Long load | Short bursts |
| --- | --- | --- | --- |
| Battery | After `nvidia-powerd` starts, also when the laptop starts | 45 W | 60 W |
| Battery | During 90 seconds of graphics load | 35 to 45 W | 60 W |
| Battery | The 2 minutes after that load | 45 W | 60 W |
| Plugged in, performance profile | During a minute of graphics load, and the 2 minutes after it | 90 W | 120 W |

Restarting `nvidia-powerd` on battery raised the limit from 35 W to 45 W. That it also makes the changes under graphics load is likely, but was not tested separately.

The limits are set again the next time the charger is connected or disconnected, or when setup runs. Until then, the laptop can use up to 10 W more than intended for long load on battery. This is accepted, because the limits matter most when plugged in, where they hold. Applying the rules again after `nvidia-powerd` starts was tried. It brought back 35 W only until the next graphics load. Disabling the service would give up the extra power it can give the graphics card.

## Check the limits

```bash
cat /sys/class/power_supply/ADP0/online
cat /sys/class/powercap/intel-rapl-mmio:0/constraint_{0,1}_power_limit_uw
systemctl is-enabled thermald
```

The first line is `1` when plugged in and `0` on battery. The limits after it are in microwatts:

- Plugged in, expect `90000000` and `120000000`.
- On battery, expect `35000000` and `60000000` right after unplugging. After a start on battery, or after graphics load on battery, the first can be up to `45000000`.

Check both power sources without graphics load, and wait a minute after unplugging or plugging in to see that the limits stay. Also unplug, plug in again after about 20 seconds, and check a minute later that the higher limits are still set. Expect `disabled` for `thermald`. The firmware has limits of its own, and the lower of the two applies.

## Undo

Remove the `configure_laptop_power_limit` call from `setup/setup.rb`, or the next setup run applies the change again. Then run:

```bash
sudo rm /etc/udev/rules.d/90-archon-laptop-power-limit.rules
sudo udevadm control --reload
sudo systemctl enable thermald
reboot
```
