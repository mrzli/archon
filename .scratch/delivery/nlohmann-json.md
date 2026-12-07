# Queue: install nlohmann-json in setup

Source: a handoff from trading-app (install nlohmann-json from archon's setup).

## 1. Add nlohmann-json to the repository packages

- Decision: in `setup/setup.rb`, `install_packages`, add `'nlohmann-json'` to
  `repository_packages` right after `'ccache'`, with an aligned comment in the
  same style: `# JSON library for C++, for trading-app's builds`. Small change,
  so it goes to a fork of the main session.
- Footprint: `setup/setup.rb`.
- Depends on: none.
- Status: integrated.
- Commits: a09734f Install nlohmann-json for trading-app's builds
- Times: started 2026-12-07 05:37, integrated 2026-12-07 05:39, 2 minutes; implementer ran about 58 s, review about 15 s.
- Measurements: fork (session model), no restarts or stalls; review on Opus found 0 blocking, 0 major, 0 minor, 1 nit (comment column, left as is); no fix rounds; first check run passed; implementer about 67k tokens, review about 44k tokens.
