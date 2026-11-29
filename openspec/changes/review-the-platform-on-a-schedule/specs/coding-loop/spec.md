## ADDED Requirements

### Requirement: `coding-loop/FR-1906` - a daily metrics review runs on the loop host

`mix lagrange.loop review --daily` SHALL start one reviewer agent session for the loop repository, with a prompt that names each input figure and the command that reads it: slot prepare median and warm hit rate of the last 24 hours, slots that built dependency apps after their seed copy, green age, red share per gate step, merges whose subject holds `without the gate`, open `probe:` and `recur:` alerts, and landed tasks with tokens per landed task. The session SHALL write `_loop/reviews/daily/DATE.md` of at most 60 lines, each figure with its value of the day before and its 7-day median, or `no source`. It SHALL write at most 2 changes with status `draft`, each citing the report, on a branch `review/daily-DATE`, and SHALL open one inbox item for the orchestrator naming the report and the branch. It SHALL NOT approve a change or edit an approved file. The `loop_host` role SHALL run it from a timer each day at 05:30 UTC. The health pass SHALL find `review:missed:daily` when the newest daily report is older than 26 hours.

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

### Requirement: `coding-loop/FR-1907` - a weekly architecture and test-quality review runs on the loop host

`mix gatehouse.tests.census` SHALL print, per package, the test files, the files that replace a tool boundary with a stand-in (a `cmd:`, `run:`, `send:` or `git:` option given a function, an executable the test writes, a module named `Fake` or `Stub`), the files that drive real git, mix, files or Postgres, and the files tagged `real_boundary`. `mix lagrange.loop review --weekly` SHALL start one reviewer agent session whose prompt names the last 7 daily reports, the `recur:` findings, the 10 library files with the most commits in 7 days with the census rows of their packages, and the census of the week before. It SHALL write `_loop/reviews/weekly/DATE.md` with the sections `Architecture`, `Tests` and `Process`, and at most 3 changes with status `draft` on a branch `review/weekly-DATE`, under the same rules as `coding-loop/FR-1906`. The `loop_host` role SHALL run it from a timer each Monday at 06:00 UTC. The health pass SHALL find `review:missed:weekly` when the newest weekly report is older than 8 days.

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
