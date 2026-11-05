## 1. Harness and the telemetry rule

- [ ] 1.1 Write `packages/gatehouse/test/mix/tasks/gatehouse_flake_test.exs` first for `testing/FR-1047/S1` to `S3` over fixture tests in a tmp package, then add `mix gatehouse.flake` by design D1. Verify S1 to S3. Oracle: a harness that runs the repeats without load passes S2 and fails S1, and one that starts the load with `System.cmd/3` in a task the caller does not link leaves processes behind in S3.
- [ ] 1.2 Write `testing/FR-1048/S1` and `S2` first in `packages/gatehouse/test/gatehouse/source_rules/telemetry_test.exs`; S1 is red on `main` with the `ArgumentError`. Then make the rule turn a raise into a finding and make `Lagrange.Observability.Catalog.events/0` read no runtime config, by design D5, and change the rule's moduledoc citation to `testing/FR-1048`. Verify S1, S2 and the existing telemetry rule tests. Oracle: rescuing every error inside the rule and returning no finding passes S2 and fails S1, which asserts the finding.

## 2. Kernel and engine flakes

Each task: run `mix gatehouse.flake <file> --repeat 20 --load 2` on `main` and record failures and seeds; confirm or refute the hypothesis by a fault injection that fails in one run (design D2); fix at the cause (design D3); verify 20 of 20 under the same command and record it as `MEASURED` with the date and scheduler count. Oracle for every task: the test alone passes on `main` already, so only the injection and the loaded repeat count; a timeout widened or a sleep added is refused. If no cause is found in one session, quarantine by design D4 and leave the task open.

- [ ] 2.1 `packages/lagrange_kernel/test/lagrange/outbox/durable_signal_test.exs`, hypothesis H1 (zero-wait mailbox checks after an out-of-process delivery). Injection to try: a 200 ms delay before the delivery's `send/2`. Verify as above.
- [ ] 2.2 `packages/lagrange_engine/test/lagrange/engine/flow/transition_signals_test.exs:73`, hypothesis H3 (the refusal flag in the test's process dictionary, read with no wait). Injection to try: run the expiry job through `Oban.Testing` outside the test process. Verify as above.
- [ ] 2.3 `packages/lagrange_engine/test/lagrange/engine/directive_exactly_once_test.exs`, hypothesis H4 (unsandboxed connections outliving a case). Injection to try: a pool size of 2 in the test repo config for the run. Verify as above, and that the property's case count is unchanged.

## 3. Gatehouse flakes

Same method and oracle as section 2.

- [ ] 3.1 `packages/gatehouse/test/gatehouse/heavy_run_test.exs` `testing/FR-935/S5`, hypothesis H2 (child VM boot against a 30 s wait). Injection to try: a 35 s `:timer.sleep` in the child's prelude. The fix starts the child with a smaller code path or waits on the child's own ready line instead of the clock. Verify as above.
- [ ] 3.2 `packages/gatehouse/test/mix/tasks/gatehouse_run_test.exs`, hypothesis H5 (a whole in-process gate against the 60 s timeout). Injection to try: one more fixture step that runs 30 s. The fix runs the gate over the smallest fixture the assertion needs. Verify as above.
- [ ] 3.3 `packages/gatehouse/test/gatehouse/reported_overflow_test.exs`, hypothesis H6. Same injection as 3.2. Verify as above.
- [ ] 3.4 `packages/gatehouse/test/gatehouse/graph_seed_ranks_test.exs`, hypothesis H7 (git, remote and Mix project built per test). Injection to try: a 20 s pause in the `git` wrapper the fixture uses. The fix builds the fixture once per module or with `git fast-import`, as `ReportTest` did. Verify as above.
- [ ] 3.5 `packages/gatehouse/test/gatehouse/maintain_test.exs` `--json` case, hypothesis H8 (decoding shared standard output). Injection to try: an async neighbour test that prints a line every 10 ms. Verify as above.

## 4. Residual checks of fixed flakes

- [ ] 4.1 Run the harness with `--repeat 20 --load 2` on `packages/lagrange_engine/test/lagrange/engine/compaction_pass_log_test.exs` and on `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_index_test.exs` and `obligation_lock_test.exs`, and record each count as `MEASURED`. Verify by reading the recorded rows. Oracle: a failure here reopens the matching flake as a task of this change with its own hypothesis, so the task is not ticked with a failure unrecorded.
  {no-behavior: recorded runs; no logic}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate name-the-load-flakes-and-fix-them-at-their-causes --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
