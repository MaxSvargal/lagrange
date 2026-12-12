## ADDED Requirements

### Requirement: `coding-loop/FR-1906` - a daily metrics review runs on the loop host

`mix lagrange.loop review --daily` SHALL start one reviewer agent session for the loop repository, with a prompt that names each input figure and the command that reads it: slot prepare median and warm hit rate of the last 24 hours, slots that built dependency apps after their seed copy, green age, red share per gate step, merges whose subject holds `without the gate`, open `probe:` and `recur:` alerts, and landed tasks with tokens per landed task. The session SHALL write `_loop/reviews/daily/DATE.md` of at most 60 lines, each figure with its value of the day before and its 7-day median, or `no source`. It SHALL write at most 2 changes with status `draft`, each citing the report, on a branch `review/daily-DATE`, and SHALL open one inbox item for the orchestrator naming the report and the branch. It SHALL NOT approve a change or edit an approved file. The `loop_host` role SHALL run it from a timer each day at 05:30 UTC. The health pass SHALL find `review:missed:daily` when the newest daily report is older than 26 hours.

The figures SHALL also hold, for the loop repository over the last 24 hours: the minutes with no running code loop while a change waits, a change waiting from the end of its refused, failed or stalled loop until its next loop starts; the refused loops whose change has no later loop while `main` moved after the refusal; the rows of `loop_leases` whose loop has ended or whose holder process on this host is gone, each with its age; the minutes each loop held the `migration` lock; the tasks ticked against `loop: [vitals: [tasks_per_day:]]`; the lane seats whose `.git/index.lock` is older than 10 minutes; and the forward pushes running longer than 10 minutes. The review SHALL write the figures to `_loop/reviews/daily/DATE.json`, from which the next reports read the day before and the 7-day median.

Each figure past its bound SHALL be one finding with its lost minutes, or tasks, and the findings SHALL be ranked by them. A finding SHALL be matched first against the open drafts whose text names its key `review:KEY`: the session extends that draft's `## Evidence`, and else writes a new draft whose `## Metric` names the key. A new draft without `## Metric` SHALL be refused like one over the cap. A committed new draft that the steward's fixed approve rule (`coding-loop/FR-594`) holds needs no person SHALL get one `process` item for the orchestrator naming it ready to approve. The report SHALL end with the top five findings, each with its draft, the owner and the expected effect read from that draft's `## Metric`.

A change named in an earlier report's top five that has since landed SHALL be measured again by the next daily report: its figure of today against its figure on the day of that report, `met` when it went down and `missed` otherwise, and a `missed` one SHALL be said in the report.

#### Scenario: a daily review writes its report and at most two drafts {#coding-loop/FR-1906/S1}
- **GIVEN** a fixture loop repository with prepared events, a fixture verdict stream and a scripted reviewer agent that writes a report and three drafts
- **WHEN** `mix lagrange.loop review --daily` runs
- **THEN** the report is at `_loop/reviews/daily/DATE.md` with each named figure, the branch `review/daily-DATE` holds two drafts with status `draft`, the third is refused and named in the inbox item, and one inbox item names the report and the branch

#### Scenario: a review that edits an approved file {#coding-loop/FR-1906/S2}
- **GIVEN** a scripted reviewer agent that also edits an approved change's `proposal.md`
- **WHEN** the review ends
- **THEN** that edit is not committed, and the inbox item names the refused path

#### Scenario: a missed daily review alerts {#coding-loop/FR-1906/S3}
- **GIVEN** a newest daily report whose mtime is 27 hours old
- **WHEN** the health pass runs
- **THEN** it finds `review:missed:daily`, and a report written afterwards resolves it

#### Scenario: the daily figures name the loop repository's lost time {#coding-loop/FR-1906/S4}
- **GIVEN** a fixture loop store with two changes refused at 14:34, one started again at 19:10 and still running and the other never, while no code loop ran between and `main` moved after the refusal, a lease of the running loop, a lease of a loop that ended, a lease whose holder process on this host is gone, a loop holding the `migration` lock for 240 minutes, 2 tasks ticked against `tasks_per_day: 10`, a lane seat whose `.git/index.lock` is 17 hours old and a forward push running for 69 minutes
- **WHEN** `mix lagrange.loop review --daily` runs
- **THEN** the figures file and the prompt hold 276 idle minutes, 1 refused loop never retried, 2 stale leases with their ages, 240 migration lock minutes for that loop, 2 of 10 tasks, 1 refusing seat and 1 hung forward push

#### Scenario: a finding extends its open draft or writes a measured one {#coding-loop/FR-1906/S5}
- **GIVEN** an open draft whose `## Metric` names `review:idle-loops`, the idle minutes and the stale leases past their bounds, and a scripted reviewer agent that extends that draft's `## Evidence` and writes one new draft with a `## Metric` naming `review:stale-leases` and one without a `## Metric`
- **WHEN** the review ends
- **THEN** the prompt ranks the idle minutes first and names the open draft for it, the extension and the measured new draft are committed, the draft without `## Metric` is refused and named, and the report ends with the top findings, each with its draft, owner and expected effect

#### Scenario: a draft that needs no person is ready to approve {#coding-loop/FR-1906/S6}
- **GIVEN** a scripted reviewer agent that writes one `level: process` draft that the steward's approve rule holds
- **WHEN** the review ends
- **THEN** one `process` item for the orchestrator names that draft ready to approve

#### Scenario: a landed improvement is measured again {#coding-loop/FR-1906/S7}
- **GIVEN** the report of the day before naming change `retry-refused-loops` in its top five for `review:idle-loops` at 276 minutes, that change archived on the base, and today's idle minutes at 276
- **WHEN** `mix lagrange.loop review --daily` runs
- **THEN** the report says the effect of `retry-refused-loops` is `missed`, 276 against 276

### Requirement: `coding-loop/FR-1907` - a weekly architecture and test-quality review runs on the loop host

`mix gatehouse.tests.census` SHALL print, per package, the test files, the files that replace a tool boundary with a stand-in (a `cmd:`, `run:`, `send:` or `git:` option given a function, an executable the test writes, a module named `Fake` or `Stub`), the files that drive real git, mix, files or Postgres, and the files tagged `real_boundary`. `mix lagrange.loop review --weekly` SHALL start one reviewer agent session whose prompt names the last 7 daily reports, the `recur:` findings, the 10 library files with the most commits in 7 days with the census rows of their packages, and the census of the week before. It SHALL write `_loop/reviews/weekly/DATE.md` with the sections `Architecture`, `Tests` and `Process`, and at most 3 changes with status `draft` on a branch `review/weekly-DATE`, under the same rules as `coding-loop/FR-1906`. The `loop_host` role SHALL run it from a timer each Monday at 06:00 UTC. The health pass SHALL find `review:missed:weekly` when the newest weekly report is older than 8 days. The weekly review SHALL read the debt rows of the main checkout (`Gatehouse.Endings`, the rows `testing/FR-1070` warns on and those of a debt ledger where one exists) and name the five nearest due in its prompt and in the report's `Process` section, each with the open draft or open item that pays it, or `none`, which the session answers with a draft.

#### Scenario: the census counts stand-ins and real boundaries {#coding-loop/FR-1907/S1}
- **GIVEN** a fixture package with one test file passing `cmd: fn ...`, one writing an executable with `File.chmod!`, one running `System.cmd("git", ...)` and one tagged `real_boundary: :mix`
- **WHEN** `mix gatehouse.tests.census` runs
- **THEN** its row counts 4 files, 2 with a stand-in, 2 driving real tools and 1 `real_boundary`

#### Scenario: a weekly review writes three sections and at most three drafts {#coding-loop/FR-1907/S2}
- **GIVEN** seven fixture daily reports and a scripted reviewer agent that writes a report and four drafts
- **WHEN** `mix lagrange.loop review --weekly` runs
- **THEN** the report has the sections `Architecture`, `Tests` and `Process`, the branch holds three drafts and the fourth is named as refused

#### Scenario: a missed weekly review alerts {#coding-loop/FR-1907/S3}
- **GIVEN** a newest weekly report whose mtime is 9 days old
- **WHEN** the health pass runs
- **THEN** it finds `review:missed:weekly`

#### Scenario: the weekly review names the nearest debt {#coding-loop/FR-1907/S4}
- **GIVEN** a main checkout with six debt rows of different end dates, one of them named by an open draft
- **WHEN** `mix lagrange.loop review --weekly` runs
- **THEN** the prompt and the report's `Process` section name the five nearest due, the one with its draft and the others with `none`
