## 1. Own-row queries (framework, class 2)

- [ ] 1.1 Add `LagrangeTestKit.Queries.written_here/0` and `own_count/3`, moved from axonn's `shared_helpers.ex:158-170`. Verify: `testing/FR-912/S1`. The oracle is a committed row from a `:committing` module, left out of the count.
- [ ] 1.2 Add the `unscoped_count` row to `LagrangeGen.TestHygiene` (design D2):
  - Widen `except:` to a list.
  - Add the row's `docs/agents/testing-practices.md` anchor row.
  - Point its `instead:` at a kit `@surface` entry for `own_count/3`.
  - Seed `hygiene_unscoped_count` with the existing hits through `mix fix`.

  Verify: `testing/FR-913/S1` and `testing/FR-913/S2` in the hygiene rule test, plus `mix gates.check` for the anchor and surface checks.

## 2. Drains run only the caller's jobs (framework, class 4)

- [ ] 2.1 Make FairEngine's `fetch_jobs/3` add the owner clause (design D1) to the `keys` CTE probes and to the `LATERAL`, but only while `Process.get(:oban_draining)` is set and an owner resolves. Rename the meta key to `lagrange_owner` in `carry_owner/1` and in `LagrangeTestKit.Owner.handle_event`. Verify:
  - `testing/FR-076/S4` and `testing/FR-076/S6`;
  - `fair_engine_locking_test.exs`, `fair_engine_test.exs` and axonn's `fair_fetch_test.exs` pass unchanged;
  - `git grep axonn_owner` is empty in Lagrange.
- [ ] 2.2 Change `Lagrange.Platform.Test.settle/2` and `Lagrange.Engine.Test.drain/3`:
  - Stage only their own scheduled and retryable jobs, with a scoped `update_all`.
  - Drain without `with_scheduled`.
  - Make `left/1` use the D1 condition.
  - Fail a settle that ends with owner-less committed jobs, naming them.

  Verify: `testing/FR-076/S1`, `S2`, `S3`, `S5` and `S7`.

## 3. Flake ledger and budget (framework)

- [ ] 3.1 Change `Gatehouse.Catches.path/1` to `path/2` (file name, default `ledger.tsv`). `retry_failures/6` appends one `flakes.tsv` row per test that passed on retry, including the passing part of a partial retry. The row's fields are listed in design D3. A failed write is printed. Verify: `testing/FR-915/S1`, `S2` and `S3`, with a stub `mix` whose first run fails two tests and whose retry fails one.
- [ ] 3.2 `mix gatehouse.quarantine --check --gate <name>` reads the ledger:
  - It rewrites the file without rows older than 14 days.
  - It counts rows for the current blob.
  - Prepush fails only on a touched test (closure through `Affected.graph/2`) or on rows from this branch. Otherwise it reports.
  - `GATEHOUSE_FLAKE_BUDGET=off` turns failures into reports.

  Pass `--gate` from `packages/gatehouse/lib/gatehouse/steps.ex:56-61` and Lagrange `ops/lib/gates.ex:301-306`. Verify: `testing/FR-916/S1` to `S4` against a fixture repo and ledger.
- [ ] 3.3 Add `.lagrange_flakes` to `ci/gate.gitlab-ci.yml`:
  - `cache:` is a list with the toolchain's entry plus `gatehouse-flakes.tsv`.
  - `before_script` and `after_script` use `!reference` to the existing scripts, plus a best-effort copy.
  - `prepush` extends `.lagrange_flakes`.

  Verify: `glab ci lint` on the file, or, where that is not available, a test that renders the merged prepush job from the YAML and asserts the cache list and the scripts. {no-behavior: CI wiring that carries a file the gate already reads}

## 4. Acts wait for the server and the page (framework, class 3)

- [ ] 4.1 Add `Lagrange.TestKit.Ack`:
  - a telemetry handler on `[:phoenix, :live_view | :live_component, :handle_event, :stop]`, attached at web kit start in `:test`, that sends `{:lagrange_ack, event, redirected?}` to the owner;
  - the lazily installed page listener that counts `phx_reply`;
  - `after_act/2` with `ack: false` and `expect: :event`.

  Add its kit `@surface` entry and the `docs/agents/testing-practices.md` row in the same commit. Verify: `verification/FR-906/S5` in a browser test. The oracle is a handler that sets a mark after a delay.
- [ ] 4.2 The journey runner:
  - takes a before-count and reads the target's bindings per interaction;
  - waits for the ack and for the count to change, or for the next page to connect after a redirect or a navigation;
  - adds the connected wait to path visits and to the `:act` session setup.

  Verify: `verification/FR-906/S1` to `S4` in browser journeys, `S2` with a `phx-target={@myself}` form.
- [ ] 4.3 Before each act, the runner checks the visibility of the `shows:` selectors up to the next act. A selector already visible fails. `stays:` asserts after the act only. Verify: `verification/FR-907/S1`, `S2` and `S3`.

## 5. Private named tables and the reset row (framework, class 1)

- [ ] 5.1 Add the table lookup and the tag (design D6):
  - `Lagrange.Owner.table/1`, which returns the name outside `:test`;
  - `LagrangeTestKit.Owner.peek/0`, with no registration;
  - `table/1`, memoised per process on the `$callers` head;
  - `private_table!/1`;
  - the DataCase `private_tables:` tag.

  Verify: `testing/FR-910/S2` and `S3` with a scratch table.
- [ ] 5.2 Make Pacing and `AuthorizationLedger` reach their tables through `table()` on request paths (design D6):
  - `handle_cast({:confirm, ...})` carries the owner into its task.
  - `handle_info({:issued, ...})`, the sweep and `ready?` keep the named table.

  Verify: `testing/FR-910/S1` with two async pacing tests under `--repeat-until-failure 20`.
- [ ] 5.3 Add the `node_reset` row with the `async_only` qualifier keyed on an explicit `async: true` (design D6), with:
  - its anchor row;
  - an `instead:` pointing at the `private_tables:` surface entry;
  - `hygiene_node_reset` seeded with the existing hits.

  Verify: `testing/FR-911/S1`, `S2` and `S3`.

## 6. Start and timing rows (framework, classes 4 and 5)

- [ ] 6.1 Add the body-scoped `{:call, ...}` form and the `unsupervised_start` row, which leaves `test_helper.exs` out. Add its anchor row, point `instead:` at `start_supervised`'s surface entry, and seed `hygiene_unsupervised_start`. Verify: `testing/FR-914/S1` and `S2`.
- [ ] 6.2 Add the `timing_budget` row on `:timer.tc`, with the `:perf` tag exemption through the existing tag mechanism. Add a held `:perf` tier to `tiers.exs`, which `Ops.TierLanes` runs with `--max-cases 1`. Add the anchor row, the `instead:` surface entry, and seed `hygiene_timing_budget`. Verify: `testing/FR-048/S4` and `S5`, and `testing/FR-048/S1` to `S3` unchanged.

## 7. Repeat until failure (framework)

- [ ] 7.1 Add `SuiteChecks.repeat_runs/3` (design D8). `Repeat.packages/4` and `Repeat.product/3` give it changed, non-steady `*_test.exs` files only, print the cost bound, and rerun a failing iteration fresh at its seed. `GATEHOUSE_REPEAT_UNTIL_FAILURE` defaults to 10. Verify: `testing/FR-917/S1`, `S2` and `S3`, with a fixture test that fails on every tenth run and a fixture that fails only when state carries over in one VM.

## 8. Browser pool (framework)

- [ ] 8.1 Confirm one browser per lane and a fresh context per test. Verify: a two-test journey module run under the Playwright protocol log shows one browser launch and two `newContext` calls. {no-behavior: checks existing pooling, no code change expected}

## 9. Docs (framework)

- [ ] 9.1 Add a `docs/agents/testing-practices.md` section on the flake ledger, the budget and repeat until failure, next to P13 (`:21`). Verify: `mix openspec.check` doc references. {no-behavior: docs for gate behaviour specified in FR-915 to FR-917}

## 10. axonn adoption (follow-up, axonn repo, after the pin bump)

- [ ] 10.1 Replace `shared_helpers.ex`'s `written_here/0` with the kit's, and migrate bare counts. Each migration lowers `hygiene_unscoped_count`. Verify: the axonn suites that used the local helper.
- [ ] 10.2 Take `private_tables: [Pacing]` in the async modules that called `Pacing.reset/0`, then drop the `# Sync:` from the frame TLS handshake test (258162786). Verify: the handshake test passes under `--repeat-until-failure 20` with those modules in the same run, through the Caddy path.
- [ ] 10.3 Remove the local journey waits that the ack makes redundant, including the one 3044856ba added, and rename any `axonn_owner` reads. Verify: the axonn browser journeys pass under `GATEHOUSE_REPEAT_UNTIL_FAILURE=10`.
