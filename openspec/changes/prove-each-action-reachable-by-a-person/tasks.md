## 1. Rows and proofs in the core

- [ ] 1.1 Write `verification/FR-1359/S1` to `S3` first in `packages/gatehouse/test/gatehouse/reachability/rows_test.exs` over row files in a tmp dir and a facts map built by hand (design D2); red on `main`, where no reader exists. Then add the row reader of design D5 under `Gatehouse.Reachability`: the four columns, the kinds per target type, the ten-character reason, `row_malformed` and `row_unknown_target` with file and line. Verify S1 to S3 and `mix test` in `packages/gatehouse`. Oracle: a three-column row and a route row of kind `background` each yield `row_malformed` naming file and line; a reader that splits on `|` without counting columns passes S1. {tokens: 60000} {tier: standard}
  Fault-injection: the reader accepts any kind for any target type.
  Caught-by: `packages/gatehouse/test/gatehouse/reachability/rows_test.exs`.
- [ ] 1.2 Write `verification/FR-1359/S4` to `S6` first in the same file; red. Then add the per-kind proofs of design D5 over the facts map, `row_stale` and `row_via_unproven`. Verify S4 to S6. Oracle: S5 fails with `row_via_unproven` and S6 passes over the same facts with the proof changed; a proof check that only tests the named module exists passes S5. {tokens: 60000} {tier: standard}
  Fault-injection: `called_by` is proven when the caller exists, whether or not it is reached.
  Caught-by: `packages/gatehouse/test/gatehouse/reachability/rows_test.exs`.

## 2. Walk, ratchet and planned rows in the core

- [ ] 2.1 Write a hand-built-facts test first in `packages/gatehouse/test/gatehouse/reachability/walk_test.exs` for the walk of design D3: an action reached from an entry, one reached only through an unreached helper, a route island, a navigation path no route serves, an undeclared task, and a facts map missing `graph`; red on `main`. Then add the one-pass walk, `action_unreachable`, `route_unreachable`, `navigation_path_unknown`, `task_undeclared` and `facts_incomplete`. Verify the test. Oracle: the helper-only action is unreachable and the missing `graph` fails with `facts_incomplete`; a walk that seeds from every module instead of the entries reaches the helper's action. {tokens: 80000}
  Fault-injection: the walk seeds from every function of the graph, not the entries.
  Caught-by: `packages/gatehouse/test/gatehouse/reachability/walk_test.exs`.
- [ ] 2.2 Write `verification/FR-1360/S1` to `S4` first in `packages/gatehouse/test/gatehouse/reachability/ratchet_test.exs` over base rows passed as data, ceiling files in a tmp dir and a list of open changes; red. Then add the debt change check, `debt_added` per target against the base, the `ui-debt` and `ui-human-exemptions` counts against `Gatehouse.Ceilings`, the notes for new rows and the green boundary note (design D8). Verify S1 to S4. Oracle: S2 fails with `debt_added` naming `C.z` while the count fell from 2 to 1; a ratchet that compares counts passes S2. {tokens: 60000}
  Fault-injection: `debt_added` compares the debt count with the base count.
  Caught-by: `packages/gatehouse/test/gatehouse/reachability/ratchet_test.exs`.
- [ ] 2.3 Write `verification/FR-1361/S1` to `S6` first in `packages/gatehouse/test/gatehouse/reachability/planned_test.exs` over change facts passed as data (status and task ticks in the tree and at the base); red. Then add the `planned` kind of design D7: its proof, `ui-planned` per change, `planned_task_done`, `planned_change_closed`, `planned_task_unknown`, `planned_relabelled`, and `planned_unsupported` when no change facts are given. Verify S1 to S6 and that `ratchet_test.exs` stays green. Oracle: S1 passes with 90 planned rows under a `ui-debt` ceiling of 1, and S5 and S6 fail; reading the task from the tree instead of the base passes S5, and skipping the base kind passes S6. {tokens: 80000}
  Fault-injection: the task's existence is read from the tree's `tasks.md`, then the base kind is not compared.
  Caught-by: `packages/gatehouse/test/gatehouse/reachability/planned_test.exs`.

## 3. Change facts

- [ ] 3.1 Write a test first in `packages/gatehouse_openspec/test/gatehouse/open_spec/change_facts_test.exs` over a fixture git repository whose base and head differ in a change's status, a task tick, an added task and an archive move; red on `main`. Then add the change-facts reader of design D8 over `Gatehouse.OpenSpec.Tasks` and `Gatehouse.Base.show/3`. Verify the test. Oracle: the facts give the base status, the base task set and the tree ticks separately; a reader that reads only the tree reports the added task as present at the base. {tokens: 60000}
  Fault-injection: the base task set is read from the working tree.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/change_facts_test.exs`.

## 4. The collector

- [ ] 4.1 Add the `reachability:` config section to `lagrange_test_kit` as a `Gatehouse.Config.Section` with the seven options of design D4 and their defaults, with a test in `packages/lagrange_test_kit/test/lagrange_test_kit/reachability/config_test.exs` that an unknown option and a non-MFA `screens:` are refused naming the key. Verify the test and `mix gatehouse.step config` on this tree. Oracle: `screens: MyMod` is refused; a section that accepts any term passes it. {tokens: 40000}
  Fault-injection: `validate/1` returns `:ok` for any keyword list.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/reachability/config_test.exs`.
- [ ] 4.2 Build a fixture product under `packages/lagrange_test_kit/test/support/reachability_fixture/`: one domain with resources and code interfaces, LiveViews with `handle_event/3` and a live component, a controller, a Reactor with one step, a router with a `live_session` and `on_mount`, a navigation function, a screens function, a mix task, a release module, and one module compiled without debug info. {no-behavior: test fixture} Verify it compiles in `MIX_ENV=test` with `--warnings-as-errors`. {tokens: 60000} {tier: standard}
- [ ] 4.3 Write `verification/FR-1355/S1` to `S5` first in `packages/lagrange_test_kit/test/lagrange_test_kit/reachability/collect_test.exs` over the fixture; red. Then add the collector of design D2: actions, interfaces, the graph from `Callers.read/1` plus code-interface, Reactor and component edges, the entries of design D3, and `no_debug_info`. Verify S1 to S5. Oracle: S4's action is reached only through the Reactor edge and S3's only builder caller is unreached; a collector without the Reactor edge fails S4. {tokens: 120000} {tier: standard}
  Fault-injection: the Reactor step edge is left out, then modules without debug info are skipped.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/reachability/collect_test.exs`.
- [ ] 4.4 Write `verification/FR-1356/S1` to `S4` first in the same file; red. Then read `screens:` into the facts and check each entry against the routers and resources (`screen_unknown`). Verify S1 to S4. Oracle: S2 names `:aprove` and S3 names `/orders/board`; a collector that adds declared actions without checking them passes S2. {tokens: 50000} {tier: standard}
  Fault-injection: declared actions are added to the reached set without a resource check.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/reachability/collect_test.exs`.
- [ ] 4.5 Write `verification/FR-1357/S1` to `S4` and `verification/FR-1358/S1` and `S2` first in the same file; red. Then collect routes, verified links per module, navigation, `skip_paths:`, product mix tasks and release functions. Verify the six scenarios. Oracle: `/orders/:id` is reached only through the `/orders` LiveView's link and `/orders/import` is not; a collector that reads links from every module of the app reaches the island. {tokens: 80000} {tier: standard}
  Fault-injection: links are read from every module, not only those of reached pages.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/reachability/collect_test.exs`.

## 5. The step

- [ ] 5.1 Add `mix lagrange_test_kit.reachability` that collects the facts, reads the change facts when `Gatehouse.OpenSpec` is loaded, runs the core, prints the three counts, the planned count per change and the notes, and exits non-zero on any finding; with a test in `packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit_reachability_test.exs` over the fixture. Verify the test and a run on the fixture. Oracle: the fixture with one unreached action exits non-zero and prints `action_unreachable`; a task that prints findings and exits zero passes the print check only. {tokens: 50000}
  Fault-injection: the task exits zero when findings exist.
  Caught-by: `packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit_reachability_test.exs`.
- [ ] 5.2 Document the key, the row format, the kinds, the planned rule and the prepush step in `packages/lagrange_test_kit/README.md`, its `usage-rules.md` and `docs/agents/gates.md`, and update the packages' surface snapshots. {no-behavior: documentation and snapshots} Verify `mix precommit` is green. {tokens: 30000} {tier: standard}

## 6. Proof on a consumer

- [ ] 6.1 Run the mix task against a read-only copy of RESHER's tree at a named commit with its rows, a `screens:` and `navigation:` written in that copy only, and compare its findings with RESHER's own gate on the same tree; record the comparison in `evidence/resher-compare.md` of this change. {no-behavior: evidence} Verify every difference is either a declared screen now covering an `operator` row or is explained in the evidence file. {tokens: 80000} {tier: standard}
- [ ] 6.2 Time the mix task on that tree three times and record the median as `MEASURED <date>` with a row in `docs/agents/measurements.md`, with the beam, edge, action and row counts for design, Complexity. {no-behavior: measurement} Verify the row exists and the design cites it. {tokens: 30000} {tier: standard}
