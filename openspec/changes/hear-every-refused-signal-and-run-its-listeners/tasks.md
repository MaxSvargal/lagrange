## 1. Signals

- [ ] 1.1 Add `Flow.Signals.sent/3` (D1) and call it from `NotifyParent` and `Media.signal/1`; verify `engine/FR-594/S1` and `S2`; oracle: a `sent/3` that logs only `:run_finished` passes S1 and fails S2.
- [ ] 1.2 Write `engine/FR-593/S1` with the seam of D2 in `packages/lagrange_engine/test/lagrange/engine/port/signal_acknowledged_test.exs`; verify it passes on the locked decision; oracle: the re-read variant named in `tell-a-caller-when-its-signal-missed-the-run` D4 (re-read the run after the engine call) answers `:run_finished` and fails S1.

## 2. Test kit

- [ ] 2.1 Make the drive drain its run's signal jobs (D3) with `listeners: false`; verify `engine/FR-595/S1` and `S2` in `packages/lagrange_engine/test/lagrange/test_kit/drive_listeners_test.exs`; oracle: adding `:effects` to `@queues` passes S1 and fails S2.
- [ ] 2.2 Run Axonn's and Reelsberry's flow suites read-only against the change and list tests that fail because a listener now runs; verify the list is recorded in this task; oracle: none, it is a survey.

## 3. Upgrade

- [ ] 3.1 Count calls per line in `Upgrade.call_sites/2` (D4); verify `platform/FR-212/S1` in `packages/lagrange_kernel/test/lagrange/product/upgrade_line_count_test.exs`; oracle: `uniq: true` kept, which prints no count.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate hear-every-refused-signal-and-run-its-listeners --strict`.
