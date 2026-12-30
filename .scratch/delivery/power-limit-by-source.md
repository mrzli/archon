# Delivery: power limits by power source

The user approved this fix on 2026-12-30. Base commit: 22e0894. Branch:
`power-limit-by-source`.

## 1. The laptop's power limits follow the charger

- Cause, confirmed by watching the live limits on 2026-12-30: about 33 s after
  the charger is unplugged, the long load limit drops from 90 W to 35 W. It was
  still 35 W five minutes after plugging in again. The burst limit stays at
  120 W. What lowers it is not known. `thermald` was off, and the firmware is
  suspected. The udev rule acts only when the powercap zone appears, so nothing
  restores the limits, and the next setup run asks for a password to do it.
- Decision: on the Legion Pro 7 16IAX10H only, the limits are 90 W long load and
  120 W short bursts when plugged in, and 35 W and 60 W on battery. They are
  applied right after a charger change and at startup, without a password.
  Setup compares the live limits with those for the current power source, and
  needs no sudo when they match. The rule file stays the one place that states
  the values. 60 W is an estimate, not a measurement.
- Footprint: `data/system/etc/udev/rules.d/90-archon-laptop-power-limit.rules`,
  `setup/laptop_power_limit.rb`, `setup/setup.rb`, `setup/main.rb`,
  `setup/tests/`, `docs/laptop-power-limit.md`, `README.md`.
- Depends on: nothing.
- Model: Opus, because the udev event order leaves design details open.
- Status: integrated.
- Commits: 73133cb, f088932.
- Times: started 2026-12-30 15:53, integrated 2026-12-30 15:59, 6 min.
  Implementer 312 s, integration 24 s.
- Measurements: Opus. No restarts. Review on Opus 5.6, 71 s plus 14 s: 0
  blocking, 0 major, 2 minor, 2 nits, 2 fix rounds. The quick replug (minor)
  was left to the live test. First checks passed. 131k tokens.
- Live test on 2026-12-30, on the laptop: passed. The limits changed 1 to 2 s
  after each of four charger changes and held for 57 to 80 s, until the next one
  or the end of the recording. A second setup run asked for no password. A quick
  replug was not repeated with the new rules, but under the old ones the limits
  held for over six minutes after a 23 s unplug. The start of the laptop is
  backlog 16.
