## 1. Settles run only the caller's jobs (framework, class 4)

- [ ] 1.1 FairEngine gets a `:test`-only `fetch_jobs/3` clause that filters by caller owner meta, or by no owner plus `written_here` (design D1). `Lagrange.Platform.Test.left/1` and `Lagrange.Engine.Test.jobs_left/1` use the same condition. Verify: `testing/FR-914/S1`, `testing/FR-914/S2`. The oracle is a committed job carrying a foreign owner that is still `available` after the settle.

## 2. Own-row queries (framework, class 2)

- [ ] 2.1 Add `LagrangeTestKit.Queries.written_here/0` and `own_count/3`, moved from axonn's `shared_helpers.ex:158-170`. Verify: `testing/FR-912/S1`. The oracle is a `:committing` module's committed row that is left out of the count.
- [ ] 2.2 Add the `unscoped_count` hygiene row in `LagrangeGen.TestHygiene`, with an `except:` on `written_here`. Raise the `test.ceiling` `lines` row by the existing hits. Verify: `testing/FR-913/S1`, `testing/FR-913/S2` in the hygiene rule test.

## 3. Flake ledger and budget (framework)

- [ ] 3.1 `retry_failures/6` appends one `flakes.tsv` row per test that passed on retry, through `Gatehouse.Catches`' path helper. A failed write is printed. Verify: `testing/FR-917/S1`, `testing/FR-917/S2`, with a stub `mix` whose first run fails one test.
- [ ] 3.2 `mix gatehouse.quarantine --check` reads the ledger: rows from the last 14 days, after the file's last commit, two or more for a test that is not quarantined. It fails for `prepush` and reports for `precommit`, and `GATEHOUSE_FLAKE_BUDGET=off` turns the failure into a report. Verify: `testing/FR-918/S1`-`S3` against a fixture repo and ledger.
- [ ] 3.3 Add a `.lagrange_flakes` cache to `ci/gate.gitlab-ci.yml` that copies the ledger in before the job and out after it. `prepush` extends it. Verify: `mix gates.check` and a YAML lint of the file. {no-behavior: CI wiring that carries a file the gate already reads}

## 4. Acts wait for the server (framework, class 3)

- [ ] 4.1 Add `LagrangeWeb.Live.AckHook` to the shell's `:sandbox` stage under its compile gate. It counts handled events and pushes `lagrange:ack`. Verify: `verification/FR-906/S3` (the `:prod` hook list) and a LiveView test that sees the push in the reply to an event.
- [ ] 4.2 The journey runner installs the listener after each visit and waits for the count above its pre-act value after each event act. `ack: false` skips the wait. Add `Lagrange.TestKit.Ack.after_act/2`. Verify: `verification/FR-906/S1`, `verification/FR-906/S2` in a browser journey. The oracle is a handler that sets a mark after a delay.
- [ ] 4.3 Before each act, the journey runner evaluates the `shows:` selectors that follow it and fails one that already matches. Verify: `verification/FR-907/S1`, `verification/FR-907/S2`.

## 5. Private named tables (framework, class 1)

- [ ] 5.1 Add `Lagrange.Owner.table/1` (inlined to the name outside `:test`), `LagrangeTestKit.Owner.table/1`, `private_table!/1`, and the DataCase `tables:` tag. Verify: `testing/FR-910/S2` with a scratch table, and `testing/FR-910/S3` against the non-test branch.
- [ ] 5.2 Pacing, the authorization ledger, the refusal collector and the credential-probe secrets reach their tables through `table()`. Verify: `testing/FR-910/S1` with two async pacing tests.
- [ ] 5.3 Add the `node_reset` hygiene row with the `async_only` qualifier in the source rule. Its `test-only` reset names are read from the surface baselines. Raise the ceiling by the existing hits. Verify: `testing/FR-911/S1`, `testing/FR-911/S2`.

## 6. Start and timing rows (framework, classes 4 and 5)

- [ ] 6.1 Add the `unsupervised_start` hygiene row and raise the ceiling by the existing hits. Verify: `testing/FR-915/S1`.
- [ ] 6.2 Add the `timing_budget` hygiene row and raise the ceiling by the existing hits. Verify: `testing/FR-916/S1`.
- [ ] 6.3 Add `docs/agents/testing-practices.md` anti-pattern rows and anchors for the five new hygiene rows and the ack helper. Verify: `mix openspec.check` doc references and the hygiene anchor test. {no-behavior: docs the rows' `anchor:` keys point at}

## 7. Repeat until failure (framework)

- [ ] 7.1 Add `SuiteChecks.repeat_runs/3`, which runs `--repeat-until-failure N` under one slot, with `GATEHOUSE_REPEAT_UNTIL_FAILURE` defaulting to 10. `Repeat.packages/4` and `Repeat.product/3` call it after the seeds and report the iteration and seed. Verify: `testing/FR-919/S1`, with a fixture test that fails on every tenth run.

## 8. Speed (framework)

- [ ] 8.1 `--full` plans its lanes through `affected_lanes/3` over `Affected.full/1`. Verify: `testing/FR-920/S1` with injected durations. Oracle: `mix test.lanes --full --dry-run` wall time of the slowest lane, measured on Lagrange before and after.
- [ ] 8.2 `Ops.Lanes.contract_lanes/1` filters through `Closure.unpassed_in/3` when no change ids are named. Verify: `testing/FR-921/S1`.
- [ ] 8.3 Check that a browser lane launches one browser and opens a fresh context per test. Verify: a two-test journey module under the protocol log counts 1 launch and 2 `newContext`. {no-behavior: asserts the pool's existing behaviour}

## 9. axonn adoption (follow-up, after the Lagrange pin bump)

- [ ] 9.1 Replace `written_here/0`, `own_run_ids/1` and `run_count/0` in `apps/axonn_web/test/support/shared_helpers.ex` with the kit's functions, and scope the unscoped counts the new row lists. Verify: the row's axonn hits fall, and the `lines` ceiling is lowered.
- [ ] 9.2 Give `frame_hostname_tls_handshake_test.exs`, `pacing_sweep_test.exs` and `platform_host_authorization_test.exs` a `tables:` tag. Remove `Pacing.reset/0` and the `# Sync: node_global` reason. Verify: each module runs `async: true` and the `sync` ceiling falls.
- [ ] 9.3 Move axonn's `:persistent_term.put/erase` and `:ets.delete_all_objects` test calls (for example `apps/axonn/test/axonn/design/backend/proof_test.exs:304`, the capture tests and the role tests) to `with_config/2` or a private table. Verify: the `node_reset` hits in axonn fall to zero, or each remaining module states its `# Sync:` reason.
- [ ] 9.4 Remove the settle workarounds in axonn tests that waited out other tests' jobs, now that the drain is scoped. Verify: the affected files pass `--repeat-until-failure 10`.
- [ ] 9.5 Wrap axonn's PhoenixTest browser acts outside journeys in `Lagrange.TestKit.Ack.after_act/2`, starting with the editor's dirty mark. Verify: those files pass `--repeat-until-failure 10` in the playwright tier.
- [ ] 9.6 Extend `.lagrange_flakes` in axonn's CI. Verify: a pipeline's after-script lists `gatehouse-flakes.tsv`.
