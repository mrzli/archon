# Laptop processor held to 45 W and 30 W

Measured 2026-12-29 on the laptop (Lenovo Legion Pro 7, Core Ultra 9 275HX), on
mains power, in five temporary clones of `nereus`, with `bin/dev check`. "Five"
is five checks at once, repeated. Limits are for long load / short bursts.

| Limits | Profile | One check | Five, median | Five, mean / max °C | Five, mean / max fan rpm | Failed tests per check, five |
| --- | --- | --- | --- | --- | --- | --- |
| 45 / 30 W, as found | performance | 21.2 s | 104 s | 67 / 76 | 2400 / 2800 | 14 to 25, both profiles |
| 45 / 30 W, as found | balanced | 21.2 s | 104 s | 67 / 76 | 2400 / 2800 | 14 to 25, both profiles |
| 90 / 120 W | performance | 11.8 s | 53 s | 79 / 104 | 3230 / 3900 | 4 to 7 |
| 120 / 160 W | performance | 12.0 s | 54 s | 87 / 103 | 4130 / 4400 | 2 to 6 |
| 165 / 210 W | performance | 12.1 s | 52 s | 88 / 104 | not averaged / 4400 | 2 to 7 |

The tests that failed mostly ran past their time limits. Each row is one session
of a few minutes, except the first two, which are two each.

- The limits are in `/sys/class/powercap/intel-rapl-mmio:0`
  (`constraint_0_power_limit_uw` and `constraint_1_power_limit_uw`). The
  firmware's own, in `intel-rapl:0`, are 165 / 210 W in `performance`, and are
  locked by the BIOS. The lower of the two sets wins.
- Omarchy installs and enables `thermald`, but neither Omarchy nor Archon sets a
  power number. No other program that does is installed. `throttled` was
  installed for a minute on 2026-06-28.
- `thermald` lowers limits: started after the test at 165 / 210 W, it set 95 W
  for long load within 15 seconds, and left 210 W. What set 30 W is unknown.
- Stopping `thermald` leaves the low limits in place.
- Switching the power profile, with `thermald` running and the low limits in
  place, changes neither set of limits.
- After a restart with `thermald` disabled, the laptop starts at 30 / 30 W, so
  the low limits come from the laptop and not from `thermald`. That raised only
  the limit for long load, to 45 W.
- Limits of 90 / 120 W, set by hand with `thermald` off, survived a sleep of 81
  seconds (`deep`). Setting them once after each start is enough.
