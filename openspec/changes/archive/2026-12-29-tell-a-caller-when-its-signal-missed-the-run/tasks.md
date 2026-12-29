## 1. Signal

- [x] 1.1 Write `signal_race_test.exs` first, with a seam that completes the run between the facade's read and the engine's lock. S1 is red on `main` (the call answers `:ok`). Then make `Flow.Signals.deliver/3` answer `{:error, {:run_finished, state}}` under the lock and map it in `Refused.from/1`. Verify `engine/FR-572/S1` and `S2`. Oracle: widening only the facade's pre-check, for example re-reading the run after the engine call, still passes S1 sometimes and fails it under the seam, because the read is outside the lock.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/flow/signals.ex -- `Flow.Signals.deliver/3` answers `{:ok, :over}` for a terminal run again (the code on `main`).
  Caught-by: packages/lagrange_engine/test/lagrange/engine/port/signal_race_test.exs:43 -- S1 gets `:ok`.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/port/agent_runs/refused.ex -- `Refused.from/1` loses its `{:run_finished, state}` clause.
  Caught-by: packages/lagrange_engine/test/lagrange/engine/port/signal_race_test.exs:43 -- detail is the tuple, not `:completed`.

## 2. Upgrade

- [x] 2.1 Write `upgrade_retarget_notice_test.exs` first on a fixture product with two call sites, red on `main` (no notice). Then add one `Igniter.add_notice/2` per rewritten call in `Upgrade.rename_call/3`, with the refusals the step states. Verify `platform/FR-141/S1` and `S2`. Oracle: one notice per file instead of per call passes S2 and fails S1 when both calls sit in one file, so the fixture puts both calls in one file.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex -- `rename_call/4` adds its notices over `Enum.uniq_by(sites, &elem(&1, 0))`, one per file.
  Caught-by: packages/lagrange_kernel/test/lagrange/product/upgrade_retarget_notice_test.exs:81 -- two calls in one file give one notice.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex -- the notice leaves out the step's answers.
  Caught-by: packages/lagrange_kernel/test/lagrange/product/upgrade_retarget_notice_test.exs:60 -- no `{:error, %Refused{reason: :run_finished}}`.
- [x] 2.2 {person: person/001-treat-error-refused-reason-run-finished.md} treat `{:error, %Refused{reason: :run_finished}}` as normal in `apps/axonn/lib/axonn/design/request.ex:190-199`, and point `AxonnWeb.Api.Refusal` at `Lagrange.Engine.Port.AgentRuns.Refused`. Verify with Axonn's own suite and `mix lagrange.canary`. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
  Deferred: attended task in the Axonn product, outside this lane.
  Recommended: the Axonn owner makes this edit in Axonn's next change; nothing in Lagrange waits on it.
- [x] 2.3 Add a characterization test showing that Igniter's `rename_function` renames nothing after an include-all. It fails, with the message of design D3, once Igniter is fixed. Verify it passes on Igniter 0.8.5. Oracle: asserting only that the call returns, without checking the source, still passes once Igniter is fixed and never tells anyone to drop the workaround. {no-behavior: its test was removed by d1a5485011}
- [x] 2.4 report the `rename_function` defect to Igniter with the fixture of 2.3 and record the issue link in `Upgrade.rename_call/3`'s doc. Posted: https://github.com/ash-project/igniter/issues/416. {no-behavior: an upstream report}
  Deferred: attended, a person reports upstream.
  Draft for the owner to post: `upstream/igniter-rename-function-after-include-all.md` (reproduction run on 2026-11-05 against igniter 0.8.5, the latest release; `main` is unchanged). Revisit date of the workaround: `ops/baselines/upstream_workarounds.tsv`, row `Lagrange.Product.Upgrade.rename_call/3`, until 2027-02-05.
  Recommended: file the Igniter report with the 2.3 fixture; the workaround and its characterization test stay until a fixed release.

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate tell-a-caller-when-its-signal-missed-the-run --strict`. {no-behavior: gate run only}
