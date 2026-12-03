# Queue: WoW add-on pins

## 1. Update three outdated add-on pins

- Decision: in `components/wow-setup/setup.sh`, update version, CurseForge CDN
  URL, and SHA-256 of three pins to the newest CurseForge releases (checked
  2026-12-03): Auctionator 354 -> 358 (file ID 9950251), Leatrix Maps
  1.60.36 -> 1.60.39 Forever build (file ID 9959095), ItemTree v1.3.0 ->
  v1.4.1 Forever build (file ID 9981851). Check each archive's top-level
  folders still match the pin's folder list. Small change: background fork.
- Footprint: `components/wow-setup/setup.sh`, tests that assert pin values.
- Depends on: none.
- Status: integrated.
- Commits: 5a14091.
- Times: started and integrated 2026-12-03; implementer about 1.5 min, review a few minutes.
- Measurements: fork on session model; no restarts; review findings none; no fix rounds; first checks run passed.
