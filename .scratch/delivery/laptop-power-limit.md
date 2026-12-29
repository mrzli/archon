# Queue: the laptop's processor power limit

Branch `laptop-power-limit`. Backlog 14. Evidence:
`.scratch/investigations/laptop-power-limit.md`.

## 1. Set 90 W and 120 W at every start, and turn thermald off

- Decision: on the laptop only, whose `/sys/class/dmi/id/product_version` is
  `Legion Pro 7 16IAX10H`, setup:
  - Installs a udev rule as `/etc/udev/rules.d/90-archon-laptop-power-limit.rules`.
    When the powercap zone `intel-rapl-mmio:0` appears, the rule writes 90000000
    to `constraint_0_power_limit_uw` (long load) and 120000000 to
    `constraint_1_power_limit_uw` (short bursts). The rule itself also matches
    the model, so it does nothing on another computer. The file is in the
    repository under `data/system/etc/udev/rules.d/`, a new folder for files that
    setup copies outside the home folder.
  - Reloads udev and triggers that one device, so the limits apply without a
    restart, only when the installed file is missing or different.
  - Disables and stops `thermald` when it is enabled or running. It does not
    remove or mask it.
  - Uses `sudo` only when something has to change, so a second run needs none.
  - Does nothing on another model, and skips `thermald` when it is not installed.
- Why udev and not a service or tmpfiles: the zone belongs to a driver that may
  load after tmpfiles ran, and udev acts when it appears. Sleep and a switch of
  the power profile do not reset the limits, so nothing else has to set them.
- Docs: `docs/laptop-power-limit.md` with what it does, why (the measurements in
  short), the hardware protection that stays, how to check it, and how to undo it.
  Update `docs/installation.md`, `AGENTS.md` and `data/AGENTS.md` only where the
  change makes them incomplete or wrong.
- Tests: in `setup/tests/`, with the existing fake commands: the laptop's first
  run, a second run without `sudo`, a changed rule, another model, and no
  `thermald`. Never touch the real `/etc` or `/sys`.
- Footprint: `setup/setup.rb` or a new file beside `setup/docker.rb`,
  `setup/tests/`, `data/system/`, `data/AGENTS.md`, `docs/`, `AGENTS.md`.
- Model: Sonnet, because the design is settled but it spans setup, a system file,
  tests and docs. Review on Opus.
- Changed while in progress: setup also applies the limits again when the live
  values are wrong, and warns when that does not help.
- Status: integrated in 72562b1, e2dc592 and 1747c00
- Times: started 2026-12-29 13:35, integrated 2026-12-29 13:43, 8 min
- Measurements: Sonnet, no restarts; first review on Opus 0 blocking, 0 major, 2
  minor, 2 nits, one fix round; second, of the added check, 2 nits; its first
  required checks passed.
