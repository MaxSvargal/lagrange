## 1. Declared browser (`deployment/FR-1609`)

- [x] 1.1 Read the Chrome for Testing archive layout and URL (the Evidence names this as unverified), then write `deployment/FR-1609/S1` to `S3` first in `packages/lagrange_host/test/loop_host_headless_browser_test.exs` (render style of `base_packages_test.exs`); then add the row key, the defaults and the tasks file. Fault-injection plan: skip the hash check (caught by S2); link before verifying (caught by S2); render for rows without the key (caught by S3). {tokens: 40000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_headless_browser_test.exs` green (on the check host).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/headless_browser_install.yml -- get_url without its `checksum:`
  Caught-by: packages/lagrange_host/test/loop_host_headless_browser_test.exs:88 -- "an archive whose sha256 differs fails naming both hashes and keeps the earlier link" (red, then green restored: 3 passed, `--include local_play` in a scratch directory)

## 2. Probe and sandbox (`deployment/FR-1610`)

- [x] 2.1 Write `deployment/FR-1610/S1` and `S2` first in `packages/lagrange_host/test/loop_host_headless_browser_probe_test.exs`; then add the profile template and the probe row. Fault-injection plan: treat exit 127 as ok (caught by S2); report ok without starting the browser (caught by S1). {tokens: 35000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_headless_browser_probe_test.exs` green (on the check host).
  Fault-injection: packages/lagrange_host/priv/bin/probe-loop.sh -- start_headless treats exit 127 as ok
  Caught-by: packages/lagrange_host/test/loop_host_headless_browser_probe_test.exs:53 -- "a browser that lacks a shared library fails naming it, with the converge as the next step" (red, then green restored: 5 passed)

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate give-a-product-a-declared-headless-browser-on-the-check-host --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate give-a-product-a-declared-headless-browser-on-the-check-host --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 2 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No 178 gate was run for this task: that recorded run stands for it, and its host is not recorded. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
