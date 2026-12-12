## Context

The loop host already runs agents on timers: the steward is a oneshot service on `lagrange-steward.timer` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.timer.j2`) that runs `mix lagrange.loop steward` as its own account. The health pass already turns a stopped automaton into one alert item (`coding-loop/FR-1616`, `coding-loop/FR-1617`). Reviews reuse both: a timer starts a session, and the health pass watches that its report appears.

## Evidence

1. `docs/agents/measurements.md` holds 93 `MEASURED` lines. The warm thresholds of 2026-11-23 (hit rate 49.8 %, median 67.1 s, 90th percentile 249.8 s) were never read again by any change, alert or lane until lgtestreview-1129 on 2026-11-29.
2. `_loop/warm` on 130, 2026-11-29: the newest sealed Lagrange seed `191ea7416b...` is from 2026-11-19 and was last used 2026-11-20. Its key `5be9b1364d...` has four `*.lock.stale-*` files from 03:13 to 05:39Z and no `COMPLETE`. Nothing alerted.
3. Draft `alert-when-green-stays-behind-main`, evidence: 8 red nightly proofs from 2026-11-20 to 2026-11-28 with no alert.
4. The census of `reproduce-each-incident-as-a-real-boundary-test` (design.md, evidence 1 to 3) took a person's lane about 15 minutes of grep. As a task it is cheap to run every week and shows the trend.
5. `git log --since=2026-11-15 --grep='without the gate'`: 7 merges in 14 days.
6. The RESHER loop on 2026-12-12, read by the owner in chat, with none of it in any figure: 22 RESHER changes sat refused from 14:34 to 19:10 after their cause was fixed, and no loop retried them. Leases of loops that had ended stayed in `loop_leases`: 151 since 2026-12-09, and 195 and 237 since 2026-12-12 09:49, with `expires_at` null, while `start_refused` said the change was `running`. Change 14 held the `migration` lock for about 4 hours while changes 16, 18 and 19 waited on it. Seat `lagrange-4` refused every run for 17 hours on a stale `.git/index.lock`. A forward push from 178 to 130 hung for 1 hour 9 minutes. The ticked tasks stayed at 148 to 150 from 14:40 to 20:30.
7. The owner on 2026-12-12 (translated): "Automate this: reviewing, proposing improvements and optimizations of the platform on a standing, automated basis, and working off technical debt." Its inputs exist: the friction report (`verification/FR-1107`), waste turned into lessons (`verification/FR-1144`), a mistake seen twice turned into a lesson and a draft (`coding-loop/FR-2058`), and the open drafts as the debt register.

## Goals / Non-Goals

Goals: every morning someone, here an agent, reads the platform's figures together and writes what to change. Every week the same happens for structure and tests. A missed review alerts. Non-goals: the proposal's.

## Decisions

- **D1. A reviewer session, not a script.** Figures are cheap to collect. Judging what they mean and writing a change is the work a person was doing in chat, so an agent session does it, under the `lagrange-reviewer` role rules: read-only on the host, writing only new drafts under `openspec/changes/` in its own worktree.
- **D2. A fixed input list.** The prompt names each figure and the command that reads it. The session does not explore beyond them, which bounds its cost. The daily budget is 150000 tokens, the weekly 400000.
- **D3. Output is a report plus drafts.** The report is a dated file on the host, at most 60 lines for the daily one. Drafts go to a branch `review/KIND-DATE` in the mirror through the runner's commit path with status `draft`, and one inbox item names both. A person or the orchestrator decides what to approve.
- **D4. Missed is a file age.** The health pass reads the newest report's mtime: 26 hours for daily, 8 days for weekly. A failed unit already alerts through the units check. A run that ended without a report is what file age catches.
- **D5. The census as a task.** `mix gatehouse.tests.census` prints one row per package: test files, files with a boundary stand-in (`cmd:`, `run:`, `send:`, `git:` options given a function, a written executable, a `Fake` or `Stub` module), files driving real git, mix, files or Postgres, and `real_boundary` files. It uses the same patterns as the evidence, so week-on-week numbers compare.
- **D6. The runner measures, the session judges.** Evidence 6 shows figures a person had to read by hand. The runner reads each daily figure from where it lives: the loop store's loops and leases (idle minutes, refused loops not retried, stale leases, migration lock minutes, ticked tasks), the lane seats' `.git/index.lock` and the process table's `git push` of the forward hook. It writes them to `DATE.json` beside the report, so the next day has the day before and the 7-day median without a new collector. The ticked-task target is `loop: [vitals: [tasks_per_day:]]`, 0 for none (`no source`).
- **D7. One finding, one draft.** A figure past its bound is a finding keyed `review:KEY` with its lost minutes. The runner ranks the findings and matches each to the open draft whose text names its key, so the session extends that draft's `## Evidence` instead of writing a parallel one. A new draft must carry a `## Metric` naming its key, which makes the next match and the effect check possible. Extending an open draft does not count against the cap.
- **D8. Ready to approve is the steward's rule.** A committed new draft that `Lagrange.Loop.Steward.Drafts.rule/3` passes needs no person, so it gets one `process` inbox item for the orchestrator; the review still approves nothing.
- **D9. The effect check reads the reports.** The top five block names each draft with its figure key. A change named there that is no longer open was landed or dropped; the next daily report sets the figure of that day against today's and says `missed` when it did not go down.
- **D10. Debt rows from what exists.** The weekly review reads `Gatehouse.Endings.near/3` of the main checkout, which holds the debt rows `testing/FR-1070` warns on, and a debt ledger's rows once `keep-a-debt-ledger-the-gates-fill` lands them there. It names the five nearest, each with the open draft naming its file or the open item the health pass opened for it.

## Risks / Trade-offs

- [A review that writes noise drafts] -> at most 2 daily and 3 weekly drafts, each citing a figure from its report. The weekly review counts the drafts the dailies wrote and how many were approved.
- [Cost] -> about 1 daily and 1 weekly session per repository, bounded by D2's budgets.
- [The loops host at 90 to 100 % load] -> a session reads files and runs no tests. The census is a text scan.
