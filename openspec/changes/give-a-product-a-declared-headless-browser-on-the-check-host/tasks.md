## 1. Declared browser (`deployment/FR-1609`)

- [ ] 1.1 Read the Chrome for Testing archive layout and URL (the Evidence names this as unverified), then write `deployment/FR-1609/S1` to `S3` first in `packages/lagrange_host/test/loop_host_headless_browser_test.exs` (render style of `base_packages_test.exs`); then add the row key, the defaults and the tasks file. Fault-injection plan: skip the hash check (caught by S2); link before verifying (caught by S2); render for rows without the key (caught by S3). {tokens: 40000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_headless_browser_test.exs` green (on the check host).

## 2. Probe and sandbox (`deployment/FR-1610`)

- [ ] 2.1 Write `deployment/FR-1610/S1` and `S2` first in `packages/lagrange_host/test/loop_host_headless_browser_probe_test.exs`; then add the profile template and the probe row. Fault-injection plan: treat exit 127 as ok (caught by S2); report ok without starting the browser (caught by S1). {tokens: 35000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_headless_browser_probe_test.exs` green (on the check host).

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate give-a-product-a-declared-headless-browser-on-the-check-host --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
