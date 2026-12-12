## Why

On 2026-11-29 the owner said (translated) that periodic reviews seem to be needed, otherwise nothing works. Today a review happens only when a person asks in a chat. The lane lgtestreview-1129 found figures the platform already held for days while nobody looked:

- The warm seed's hit rate of 49.8 % against a 90 % target was written to `docs/agents/measurements.md` on 2026-11-23 (task 7.1 of `start-loop-worktrees-from-a-warm-build`). Nothing read it again. Since 2026-11-20 no Lagrange slot has started from a seed, because the newest sealed Lagrange seed is from 2026-11-19 and `mix.lock` has moved five times since.
- `refs/heads/green` stayed at `d0d9980c1` from 2026-11-20 to 2026-11-28 while every nightly proof was red (draft `alert-when-green-stays-behind-main`).
- 7 merges "without the gate" in 14 days. The test suites of the most changed loop modules never run real `mix` (`reproduce-each-incident-as-a-real-boundary-test`, design.md evidence 3).
- 346 of 726 open changes have a `## Metric`, and no code reads one (`prove-each-fix-on-the-real-host`).

Single alerts cover one fault each (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:139`). A review looks across them, asks what keeps going wrong, and writes the change that removes the cause.

## What Changes

- **A daily metrics review (`coding-loop/FR-1906`).** A loop host timer runs one reviewer agent session per loop repository each day at 05:30 UTC. It reads a fixed list of figures and the open alerts, and writes a report of at most 60 lines to `_loop/reviews/daily/DATE.md`. Each figure appears with its value of the day before and its 7-day median. The figures are slot prepare median and warm hit rate, slots that built dependencies themselves, green age, red share per gate step, ungated hotfix merges, probe failures, `recur:` findings, and landed tasks with tokens per landed task. The session writes at most 2 draft changes, each citing the report. It opens one inbox item for the orchestrator naming the report and the drafts. It never approves, and never edits approved text.
- **A weekly architecture and test-quality review (`coding-loop/FR-1907`).** A Monday 06:00 UTC timer runs one reviewer session that reads the week's daily reports, the `recur:` findings, the 10 most changed library files, and a test boundary census printed by `mix gatehouse.tests.census`. Per package, the census counts test files that replace a tool boundary with a stand-in, files that drive real git, mix, files or Postgres, and `real_boundary` tests. The session writes a report to `_loop/reviews/weekly/DATE.md` with three sections, Architecture, Tests and Process, and at most 3 draft changes.
- **Figures of lost time, ranked findings and their effect (amended 2026-12-12).** The daily figures add, per loop repository, the minutes with no running code loop while changes wait, refused loops never retried after `main` moved, leases of ended loops or gone holders with their age, minutes each loop held the migration lock, ticked tasks against the plan target, lane seats refusing runs on a stale `.git/index.lock` and hung forward pushes (design.md, evidence 6). Each finding is ranked by its lost minutes, extends the open draft that names it or becomes a new draft with a `## Metric`; a draft that needs no person goes to the orchestrator inbox as ready to approve; the report ends with the top five and their owners and expected effect; a landed improvement is measured again the next day. The weekly review names the five nearest debt rows, each with its draft or item.
- **A missed review is an alert.** The health pass finds `review:missed:daily` when the newest daily report is older than 26 hours, and `review:missed:weekly` when the newest weekly report is older than 8 days.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1906` and `coding-loop/FR-1907` (added). Each adds one check to the health pass of `coding-loop/FR-1616`.

## Non-Goals

- A dashboard: the report is a text file, and its figures are commands an agent can rerun.
- Reviews by a person: the person reads the inbox item and approves drafts, as today.
- New figures: each figure is read from where it already lives (prepared events of `coding-loop/FR-451`, the verdict stream, git, the alert items). A figure with no source is named in the report as `no source`. That is a finding for the weekly review, not a new collector.

## Metric

- Days in the last 14 with a written platform review: 0. Target: 14 of 14 daily, 2 of 2 weekly.
- Probe: `test $(( $(date +%s) - $(stat -c %Y "$(ls -t /home/dev1/loops/_loop/reviews/daily/*.md | head -1)") )) -lt 93600` on the loops host, exit 0 when a daily report is younger than 26 hours.
- Owner: orchestrator.

## Impact

- `packages/lagrange_loop`: `loop: [vitals: [tasks_per_day:]]`; `mix lagrange.loop review --daily|--weekly` (it starts the reviewer session as the steward starts its own, and writes the report), the role prompts `review-daily` and `review-weekly`, and two checks in `Lagrange.Loop.HealthPass.findings/1`.
- `packages/gatehouse`: `mix gatehouse.tests.census`.
- `packages/lagrange_host`: the `loop_host` role gains two timers and services next to `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.timer.j2`.
