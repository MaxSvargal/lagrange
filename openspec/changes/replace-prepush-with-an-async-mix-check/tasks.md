## 1. The command (target: no `mix prepush` in Lagrange or a generated app)

- [ ] 1.1 Rewrite `verification/FR-066/S2` in `packages/lagrange_gen/test/lagrange_gen/generated_app_gates_test.exs` to read the `check` alias and no `prepush` alias, then rename the alias in `packages/lagrange_gen/priv/base/mix.exs.eex` and in the root `mix.exs` (its `preferred_envs` too), and in the starter and example `mix.exs` and the gatehouse alias snippets; the orchestrator's tools in `ops/lib/land.ex`, `land_batch.ex` and `ship.ex` run `mix check`, the CI job is `check`, and `Gatehouse.HeavyRun.Seat` reads `mix check` as the `prepush` kind; update `ops/test/land_test.exs`, `ops/test/land_batch_test.exs`, `ops/test/gate_slot_aliases_test.exs`, `ops/test/ci_flake_ledger_cache_test.exs` and `ops/test/promoted/run_ci_through_the_gates/ci_runs_the_gates_test.exs` to the new name; and point every doc and usage line that tells a person to run `mix prepush` at `mix check`. Oracle: the old template keeps `prepush:` and fails S2. {tokens: 20000}

## 2. The host's check (target: each main move proved once, at its newest tip)

- [ ] 2.1 Write `deployment/FR-295/S1` to `S6` in `packages/lagrange_host/test/loop_host_green_proof_test.exs`: the push writes the request and runs no mix, the check service proves with `mix check` and moves green, the fallback to `mix prepush`, the nightly timer on by default, a red proof, coalescing of two pushes during a proof and a held lock, and the deploy request. Then: `templates/post-receive.j2` writes `lagrange-check-request`; new `templates/lagrange-check.path.j2` and `lagrange-check.service.j2`, installed and enabled by `tasks/green_full.yml`; `files/lagrange-green` takes `--all-tiers`, records `lagrange-check`, loops to the newest tip and writes the deploy request; `files/lagrange-prepush` runs `mix check` where the clone defines it; `defaults/main.yml` sets the schedule back to `*-*-* 03:00:00`. Oracle: a `lagrange-green` that proves once and ends leaves the newest tip of S5 unproved. {tokens: 60000}
- [ ] 2.2 Write `deployment/FR-9181/S1` and `S2` in `packages/lagrange_host/test/loop_host_green_proof_test.exs` with a stub probe that logs its arguments; then the bisect in `files/lagrange-green`, the probe `files/lagrange-check-probe` installed by `tasks/checkouts.yml` as `lagrange_loop_check_probe`, and the culprit record. Oracle: a bisect that probes the tip runs one probe too many in S2. {after: 2.1} {tokens: 40000}
- [ ] 2.3 Modify `coding-loop/FR-1648`: `templates/lagrange-health.service.j2` passes `--mirrors` over `lagrange_loop_repos`; write S5 in the health unit's converge test. {tokens: 8000}

## 3. The loop (target: no loop wait on the full proof)

- [ ] 3.1 Write `coding-loop/FR-10017/S1` in `packages/lagrange_loop/test/lagrange/loop/main_repair_test.exs`; then `Lagrange.Loop.MainRepair` reads `lagrange-green-culprit` into the item and the repair change. Oracle: without the read the item's data holds no culprit. {tokens: 25000}
- [ ] 3.2 Rewrite `coding-loop/FR-045/S1` and `S4` in `packages/lagrange_loop/test/lagrange/loop/staging_test.exs` and drop the grading tests; then `Lagrange.Loop.Staging` deploys `origin/green`, waits without it, never grades, and stages a verdict row's commit only once green contains it. Oracle: a tick that deploys the base head fails S4. {tokens: 40000}
- [ ] 3.3 The default `finish_gate` becomes `precommit` in `config.ex`; `runner.ex` drops `:main_and_green` and the prepush keep-going (`coding-loop/FR-1980` removed); `pin_bump.ex` defaults to `precommit`; `deps_drift.ex` drops its `mix prepush` step; the steward's `land` takes a green `precommit` or `prepush` row and `priv/steward.example.exs` triggers on `precommit`. Update the tests that held the old defaults. Oracle: a runner test reading the default finish gate sees `prepush`. {tokens: 30000}

## 4. RESHER

- [ ] 4.1 In RESHER, drop `finish_gate: "prepush"` from `.gatehouse.exs` and rename the `prepush` alias of `mix.exs` to `check`, one commit with no person trailer; `contract.yaml` untouched. {no-behavior: product configuration} {tokens: 5000}

## 5. Gates and rollout

- [ ] 5.1 `mix openspec.check` clean and one lane-gate precommit green. {no-behavior: gate runs} {tokens: 5000}
- [ ] 5.2 {needs: host 178} Converge 178 and check `systemctl --user list-units 'lagrange-check*'` of the prepush account names the path unit active; after the next landing, the check's log and green moving to it. {no-behavior: a rollout check} {tokens: 4000}
