## 1. Host role

- [x] 1.1 Write `deployment/FR-423/S1` and `S2` first in `packages/lagrange_host/test/loop_host_prepush_nightly_tiers_test.exs` with a scripted `mix` in the seat clone; red while a product without `test.tiers` ends the nightly with exit 1. Then apply design D1 in `roles/loop_host/files/lagrange-prepush`. Verify both scenarios pass. {tokens: 60000}
  Verify: `mix test --include local_play test/loop_host_prepush_nightly_tiers_test.exs` in `packages/lagrange_host`; S1 red before D1 (exit 1 on a product without `test.tiers`), green after; the helper also writes `note` on the verdict row (`lagrange-verdict` takes a `note` key).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- `if mix help test.tiers >/dev/null 2>&1; then` became `if true; then`
  Caught-by: packages/lagrange_host/test/loop_host_prepush_nightly_tiers_test.exs -- "a product without tiers is green on a green tree and says so"
- [x] 1.2 Write `deployment/FR-424/S1` to `S3` first in `packages/lagrange_host/test/loop_host_browser_path_test.exs` with a fixture cache and `browsers.json`; red while no `chromium` link is written. Then apply design D2 in `roles/loop_host/files/lagrange-browser` and the role tasks that call it per account. Verify the scenarios pass. {tokens: 70000}
  Verify: `mix test --include local_play test/loop_host_browser_path_test.exs` in `packages/lagrange_host`; S1 to S3 red before D2 (no link, no pool-user step), green after; `lagrange-as` already puts `~/.local/bin` first on PATH for every unit that runs through it (prepush, lane gate, green), the loop unit carries it already.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-browser -- the `--version` run's `|| fail "$bin does not run --version" "$out"` became `|| true`
  Caught-by: packages/lagrange_host/test/loop_host_browser_path_test.exs -- "a pinned chromium that does not run is named and ends 1"

## 2. Loop

- [x] 2.1 Write `coding-loop/FR-522/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_share_test.exs`, two repositories on one store; red while the second repository waits on the limit with no loop running. Then apply design D3 in `Lagrange.Loop.Watch` and `Lagrange.Loop.Limits`. Verify the scenarios pass and `watch_rank_test.exs` stays green. {tokens: 90000}
  Verify: `watch_share_test.exs` S1 to S3 red before D3 (A took the freed slot; B's wait named the machine's limit), green after; `watch_rank_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `over_share/3` returned nil for every share
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_share_test.exs -- "coding-loop/FR-522/S1 a starved repository takes the next slot"
  Decision: another repository "waits" when it has an open `wait` item whose reason is the machine's limit or a share wait (`Limits.holders/1`); off a systemd host the loops in flight add the other repositories' live loops.
- [x] 2.2 Write `coding-loop/FR-523/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/load_admission_steal_test.exs` with a scripted reader; red while load 30 with steal 0.4 on 16 cores is held at a bound of 16. Then apply design D4. Verify the scenarios pass. {tokens: 60000}
  Verify: `load_admission_steal_test.exs` S1 and S2 red before D4 (status read `waiting: load 30 over 16`; the profile refused `load_per_core`), green after; `load_admission_test.exs` and `host_profile_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/load_admission.ex -- `load = reading.load * (1 - steal)` became `load = reading.load`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/load_admission_steal_test.exs -- "coding-loop/FR-523/S1 stolen time does not hold a turn"
  Result: dropping `:load_per_core` from the host profile's budgets failed "coding-loop/FR-523/S2 the host profile sets the bound" alone.
  Note (same template as `load_per_core`, orchestrator 2026-11-17): dev1 never built a warm seed (MEASURED 2026-11-17: 75 prepared events, 0 from a seed, median 1323 s), because `HostProfile.pool/1` is nil without `slots` or `lanes` and `roles/loop_host/templates/host_profile.exs.j2` wrote no `slots` key. The template now writes `slots` from the owner row, and the host inventory sets `slots: 4` on the dev1 owner row (dev2 runs turns under that row and has no profile of its own).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2 -- `slots` dropped from the written keys
  Caught-by: packages/lagrange_host/test/loop_host_checkouts_test.exs -- "deployment/FR-250/S4 the profile is written from the row, a hand edit is restored, and the old file is only noticed" (`terms[:slots] == 4`)

## 3. Gates

- [x] 3.1 Write `verification/FR-1303/S1` and `S2` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_code_globs_test.exs`; red while a test changed beside a `tools/**` file is a finding under `code: ["tools/**"]`. Then apply design D5. Verify the scenarios pass and `test_integrity_test.exs` stays green. {tokens: 50000}
  Verified: `mix test test/gatehouse/source_rules/` in `packages/gatehouse` passes (48 tests), S1 and S2 included.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex -- `rewritten/5` ignored `integrity: [code: globs]` and kept `implementation?/1` only
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/test_integrity_code_globs_test.exs:31 -- "a tools file counts as code under `code:` naming tools"
- [x] 3.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate fill-a-loop-hosts-slots-found-on-1117 --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verified: `mix precommit` was red only on the format of `loop_host_browser_path_test.exs`, fixed with `mix format` (check exits 0); `mix gatehouse.openspec.ids` 0 collisions; `mix gatehouse.openspec.check` reports only SpecBytes on the coding-loop, deployment and verification specs, over the cap on the base too; `openspec validate --strict` valid; `mix gatehouse.step citations --all` passed.
