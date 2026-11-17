## 1. Host role

- [ ] 1.1 Write `deployment/FR-423/S1` and `S2` first in `packages/lagrange_host/test/loop_host_prepush_nightly_tiers_test.exs` with a scripted `mix` in the seat clone; red while a product without `test.tiers` ends the nightly with exit 1. Then apply design D1 in `roles/loop_host/files/lagrange-prepush`. Verify both scenarios pass. {tokens: 60000}
- [ ] 1.2 Write `deployment/FR-424/S1` to `S3` first in `packages/lagrange_host/test/loop_host_browser_path_test.exs` with a fixture cache and `browsers.json`; red while no `chromium` link is written. Then apply design D2 in `roles/loop_host/files/lagrange-browser` and the role tasks that call it per account. Verify the scenarios pass. {tokens: 70000}

## 2. Loop

- [ ] 2.1 Write `coding-loop/FR-522/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_share_test.exs`, two repositories on one store; red while the second repository waits on the limit with no loop running. Then apply design D3 in `Lagrange.Loop.Watch` and `Lagrange.Loop.Limits`. Verify the scenarios pass and `watch_rank_test.exs` stays green. {tokens: 90000}
- [ ] 2.2 Write `coding-loop/FR-523/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/load_admission_steal_test.exs` with a scripted reader; red while load 30 with steal 0.4 on 16 cores is held at a bound of 16. Then apply design D4. Verify the scenarios pass. {tokens: 60000}

## 3. Gates

- [ ] 3.1 Write `verification/FR-1303/S1` and `S2` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_code_globs_test.exs`; red while a test changed beside a `tools/**` file is a finding under `code: ["tools/**"]`. Then apply design D5. Verify the scenarios pass and `test_integrity_test.exs` stays green. {tokens: 50000}
- [ ] 3.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate fill-a-loop-hosts-slots-found-on-1117 --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
