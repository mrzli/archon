# Delivery: power limits after nvidia-powerd starts

The user approved this fix on 2026-12-30. Base commit: 9543c25. Branch:
`power-limit-after-nvidia-powerd`. It takes up backlog 16.

## 1. The laptop's power limits are applied again after nvidia-powerd starts

- Cause, confirmed by a live test on 2026-12-30: on battery, restarting
  `nvidia-powerd` changes the long load limit from 35 W to 45 W within 5
  seconds. At startup it starts after the udev rules have run. Applying the
  rules again brought back 35 W, which stayed for the 2.5 minutes watched.
- Decision: on the Legion Pro 7 16IAX10H only, setup installs a systemd drop-in
  for `nvidia-powerd.service` that applies the udev rules again shortly after
  each start of the service, including a restart. `nvidia-powerd` stays
  enabled. The rules file stays the one place that states the limits. The
  drop-in must not delay the start of the laptop or make `nvidia-powerd` fail.
  The service does not signal when it has set the limit, so a delay is needed.
  Setup needs no sudo when everything is in place.
- Footprint: `data/system/etc/systemd/system/nvidia-powerd.service.d/`,
  `setup/laptop_power_limit.rb`, `setup/setup.rb`, `setup/main.rb`,
  `setup/tests/`, `docs/laptop-power-limit.md`.
- Depends on: nothing.
- Model: Opus, because how the delayed step runs leaves design details open.
- Status: integrated.
- Commits: cb726e4, 3cfdd5e, 0b0380a.
- Times: started 2026-12-30 16:57, integrated 2026-12-30 17:03, 6 min.
  Implementer's first run 290 s.
- Measurements: Opus. No restarts. Review on Opus 5.6, 38 s: 0 blocking,
  0 major, 0 minor, 2 nits, 1 fix round. The main agent then had a check that
  relied on undocumented systemd properties removed. Review of that, 16 s: no
  findings. First checks passed. 122k tokens for the first run.
- Live test, for the user after integration: run setup, start on battery and
  check the limits, and check them under GPU load on battery.
