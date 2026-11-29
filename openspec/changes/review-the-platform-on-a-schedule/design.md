## Context

The loop host already runs agents on timers: the steward is a oneshot service on `lagrange-steward.timer` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.timer.j2`) that runs `mix lagrange.loop steward` as its own account. The health pass already turns a stopped automaton into one alert item (`coding-loop/FR-1616`, `coding-loop/FR-1617`). Reviews reuse both: a timer starts a session, and the health pass watches that its report appears.

## Evidence

1. `docs/agents/measurements.md` holds 93 `MEASURED` lines. The warm thresholds of 2026-11-23 (hit rate 49.8 %, median 67.1 s, 90th percentile 249.8 s) were never read again by any change, alert or lane until lgtestreview-1129 on 2026-11-29.
2. `_loop/warm` on 130, 2026-11-29: the newest sealed Lagrange seed `191ea7416b...` is from 2026-11-19 and was last used 2026-11-20. Its key `5be9b1364d...` has four `*.lock.stale-*` files from 03:13 to 05:39Z and no `COMPLETE`. Nothing alerted.
3. Draft `alert-when-green-stays-behind-main`, evidence: 8 red nightly proofs from 2026-11-20 to 2026-11-28 with no alert.
4. The census of `reproduce-each-incident-as-a-real-boundary-test` (design.md, evidence 1 to 3) took a person's lane about 15 minutes of grep. As a task it is cheap to run every week and shows the trend.
5. `git log --since=2026-11-15 --grep='without the gate'`: 7 merges in 14 days.

## Goals / Non-Goals

Goals: every morning someone, here an agent, reads the platform's figures together and writes what to change. Every week the same happens for structure and tests. A missed review alerts. Non-goals: the proposal's.

## Decisions

- **D1. A reviewer session, not a script.** Figures are cheap to collect. Judging what they mean and writing a change is the work a person was doing in chat, so an agent session does it, under the `lagrange-reviewer` role rules: read-only on the host, writing only new drafts under `openspec/changes/` in its own worktree.
- **D2. A fixed input list.** The prompt names each figure and the command that reads it. The session does not explore beyond them, which bounds its cost. The daily budget is 150000 tokens, the weekly 400000.
- **D3. Output is a report plus drafts.** The report is a dated file on the host, at most 60 lines for the daily one. Drafts go to a branch `review/KIND-DATE` in the mirror through the runner's commit path with status `draft`, and one inbox item names both. A person or the orchestrator decides what to approve.
- **D4. Missed is a file age.** The health pass reads the newest report's mtime: 26 hours for daily, 8 days for weekly. A failed unit already alerts through the units check. A run that ended without a report is what file age catches.
- **D5. The census as a task.** `mix gatehouse.tests.census` prints one row per package: test files, files with a boundary stand-in (`cmd:`, `run:`, `send:`, `git:` options given a function, a written executable, a `Fake` or `Stub` module), files driving real git, mix, files or Postgres, and `real_boundary` files. It uses the same patterns as the evidence, so week-on-week numbers compare.

## Risks / Trade-offs

- [A review that writes noise drafts] -> at most 2 daily and 3 weekly drafts, each citing a figure from its report. The weekly review counts the drafts the dailies wrote and how many were approved.
- [Cost] -> about 1 daily and 1 weekly session per repository, bounded by D2's budgets.
- [The loops host at 90 to 100 % load] -> a session reads files and runs no tests. The census is a text scan.
