## 1. Word the failure

- [x] 1.1 `LagrangeWeb.Shell.Transcript.Presenter.failure_detail/2` asks `Panes.label(panes, {:revision_failure, subtype})` before the stored detail. Verify: Axonn compiles against this tree with `--warnings-as-errors`, and its `studio/FR-1013` pane labels pass. Code done; the kit has no transcript presenter test, so `web-shell/FR-441/S1` and `S2` are unverified here.
- [x] 1.2 A presenter test for `web-shell/FR-441/S1` and `S2` in `packages/lagrange_web_kit/test/`. Verify: it fails with the pane label ignored.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/shell/transcript/presenter.ex -- replaced `Panes.label(panes, {:revision_failure, reason["subtype"]})` with `nil` in failure_detail/2
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/shell/transcript/revision_and_lane_words_test.exs -- "a pane that words the failure replaces the engine's detail"
