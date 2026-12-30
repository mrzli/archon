# Delivery: remove the nvidia-powerd drop-in

The user approved this on 2026-12-30, after the live tests below. Base commit:
59f0cd6. Branch: `power-limit-after-nvidia-powerd`.

## 1. Setup no longer applies the power limits after nvidia-powerd starts

- Reason: tests on the laptop on 2026-12-30 with a Blender render on the
  graphics card. On battery, the long load limit moved between 35 and 45 W
  during the load and stayed at 45 W for the 2 minutes watched after it, so the
  drop-in only helps until the first such load. Plugged in, with the performance
  profile, the limits stayed at 90 and 120 W during a minute of load and the 2
  minutes after it.
- Decision: remove the drop-in and everything that only it needed, by reverting
  cb726e4, 3cfdd5e and 0b0380a. The udev rules stay as they are, including the
  battery limits. The documentation records the test results, and that on
  battery the long load limit is between 35 and 45 W.
- Footprint: the files of those three commits.
- Depends on: nothing.
- Model: a fork, on Opus, because the change is a revert and a few doc lines.
- Status: in progress.
- Times: started 2026-12-30 17:25.
