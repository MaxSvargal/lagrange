## Why

On 2026-11-29 fixes landed on Lagrange main and did not act for hours, in four ways: a host repository pins Lagrange by hand (the `mix.exs` ref and `mix.lock`) and converges only when the orchestrator starts one; the RESHER checkout on 130 pins Lagrange `c03a645e9`, 34 commits behind green; 178's `lagrange-lane-gate` predates main's `loop_host` role; and a loop run started before a profile change ran old code and an old pool for 12 hours (run `44e51be2`). Each lag was found by a person reading refs by hand. The platform already knows every number involved: the host's source record (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/source.yml:2`), each product's `mix.lock` pin, green (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:80`), and the restart path of a run unit (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1181`). Nothing compares them, and nothing ends a run on old code. See design.md, Evidence.

## Evidence

- 2026-11-29: see Why and design.md.
- Measured by the orchestrator on 2026-12-06: the RESHER pin of Lagrange (a9b8feb4bb, raised by hand on 2026-12-04) was 1923 commits behind Lagrange main, and the landed fix f96ff7e63 (blank-ask crash) never reached the RESHER loop, so 7 runs could not be answered. `coding-loop/FR-1915` alerts on that lag; the raise itself is `raise-a-consumers-pin-after-a-green-platform-main` (`platform/FR-317`, `coding-loop/FR-625`), which design D5 defers to.

## What Changes

One rule: **a landed fix reaches every host and every running process within one bound, or the orchestrator is told.**

- **A deployed Lagrange commit that lags green is one alert (`coding-loop/FR-1915`).** The health pass (`coding-loop/FR-1616`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:144`) reads the host's source record, the commit of the Lagrange checkout it runs in, and the git `lagrange` pin of each product root a watch of the host ticks in (its `watch_tick:` setting), against that checkout's `origin/green` (fetched first). When green moved past one of them over `delivery_lag_hours` (2) ago, it finds `delivery:lag:WHAT` (`host:HOST`, `checkout:REPO`, `pin:REPO`), naming the commit, the time green moved past it and the act.
- **A run on old code ends after its task (`coding-loop/FR-1916`).** After each task, before the next one, the runner (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:709`) asks whether any loaded module of the loop's applications differs from its object file on disk (`:code.modified_modules/0`). If so it records `code_moved` and ends with 75; the run unit's `RestartForceExitStatus=75` starts it again on the installed build and `--loop` resumes it. No process runs old code past one task.
- **Auto pin bump plus converge after green: design only** (design.md, D5). No code in this change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1915` (added, one check of `coding-loop/FR-1616`), `coding-loop/FR-1916` (added).

## Supersedes and folds in

- Folds in nothing and supersedes no open draft: no open draft compares deployed commits with green or ends a run on old code.
- Complements the draft `alert-when-green-stays-behind-main` (`coding-loop/FR-1648`, green against main): with both, every step from main to a running process has one alert, main to green there, green to deployed here.
- Overlaps the draft `name-a-mirror-green-with-no-owner-or-older-than-its-bound` (`deployment/FR-1584`) only on reading green's age; unchanged.
- The approved, unbuilt `raise-a-lagging-product-pin-from-the-steward` (`coding-loop/FR-721`, `coding-loop/FR-722`, counts commits, ceiling 50) and `keep-each-hosts-platform-pin-at-main` (`deployment/FR-1601`, the converge's `PIN-LAG` row) measure lag in commits at one moment; this measures it in hours since green, the bound the owner asked for. D5 names which of them the auto path reuses. They are approved and stay as they are; a person decides whether this alert replaces `coding-loop/FR-721`'s `pin_lag` event (open question in design.md).

## Non-Goals

- Moving any pin or converging any host: the alert names the act; D5 designs the automatic path.
- 178's gate scripts: 178 runs no health pass and holds no source record readable from 130; D5 covers it.
- Ending a run mid-task: a task is the unit the runner commits and resumes.

## Metric

- Hours a landed green fix went unapplied on 130 or a product pin with no alert: at least 8 on 2026-11-29 (RESHER pin). Target: an alert within one health period after 2 h.
- Hours a run ran old code: 12 (run `44e51be2`). Target: one task.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`: one limit, one check call; `packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex` (new).
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `packages/lagrange_loop/lib/lagrange/loop/crashes.ex`: one check between tasks.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: the `health` verb passes its checkout.
- Tests: `packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs`, `packages/lagrange_loop/test/lagrange/loop/runner_code_moved_test.exs`.
