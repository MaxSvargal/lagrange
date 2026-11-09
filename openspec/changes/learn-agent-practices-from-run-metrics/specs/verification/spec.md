## ADDED Requirements

### Requirement: `verification/FR-1143` - a hook warns once when a call is about to be a waste signal and never blocks

A `PreToolUse` hook `waste-warn.sh` on `Read|Bash` SHALL, for a `Read`
with neither `offset` nor `limit` of a file over `waste: [whole_read_lines:]`
lines, add one line of context naming the signal, the path and its line
count; for a `Read` of a path read earlier under the same key whose size
and modification time are unchanged, add one line naming `reread`; for a
`Bash` whose command equals the previous `poll_run` minus one commands
under the same key, add one line naming `poll`; and for a `Bash` without
`run_in_background` whose command starts with a prefix of `waste:
[slow_commands:]` (initial `mix precommit`, `mix prepush`, `mix test`),
add one line naming `slow_foreground`. It SHALL give each signal once per
target per key, where the key is the hook input's agent id when present
and its session id otherwise; keep only hashes, sizes and times in the
table under `<git-common-dir>/gatehouse/waste-seen/`; append one
`waste_warned` event with the signal and the key per warning; print no
`deny` and exit 0 in every case, including its own errors; and print
nothing when `waste: [warn: false]`.

#### Scenario: a long read warns {#verification/FR-1143/S1}
- **GIVEN** a fixture file of 912 lines and a `Read` input of it with no `offset` and no `limit`
- **WHEN** the hook runs
- **THEN** it prints one JSON object whose context line holds `whole_read`, the path and `912`, and exits 0

#### Scenario: a part, or a short file, does not warn {#verification/FR-1143/S2}
- **GIVEN** the same file read with `limit` 100, and a 399-line file read with neither
- **WHEN** the hook runs for each
- **THEN** it prints nothing and exits 0

#### Scenario: an unchanged reread warns once {#verification/FR-1143/S3}
- **GIVEN** a key that read `a.ex` and a third `Read` of it after the file was edited between the second and the third
- **WHEN** the hook runs for the second read, again for the second read, and for the third
- **THEN** the first prints a `reread` line, the repeat prints nothing, and the third prints nothing

#### Scenario: a poll and a slow foreground command warn {#verification/FR-1143/S4}
- **GIVEN** a key whose last three `Bash` commands were `mix test x`, and a fourth `mix test x` without `run_in_background`
- **WHEN** the hook runs for the fourth
- **THEN** it prints one line naming `poll` and one naming `slow_foreground`, and for the same command with `run_in_background` true it prints a `poll` line only

#### Scenario: a warning is never a block {#verification/FR-1143/S5}
- **GIVEN** the inputs of S1, S3 and S4, and an unreadable table file
- **WHEN** the hook runs for each
- **THEN** every exit code is 0, no output holds `deny`, and the unreadable table prints nothing

#### Scenario: the table and the event hold no text {#verification/FR-1143/S6}
- **GIVEN** a `Read` of a path and a `Bash` command that contain `SECRET-TEXT-42`
- **WHEN** the hook runs for both
- **THEN** the table file and the events file do not contain `SECRET-TEXT-42` or the path, and one `waste_warned` event exists per warning

#### Scenario: the hook can be silenced {#verification/FR-1143/S7}
- **GIVEN** `.gatehouse.exs` with `waste: [warn: false]` and the input of S1
- **WHEN** the hook runs
- **THEN** it prints nothing and writes no event

#### Scenario: a subagent has its own key {#verification/FR-1143/S8}
- **GIVEN** the input of S3's second read under agent ids `A` and `B` in one session
- **WHEN** the hook runs for each
- **THEN** a `reread` line appears for the key that read the file and none for the other

### Requirement: `verification/FR-1144` - waste reaches the lessons ledger by share and a draft carries the metric evidence

When `openspec/lessons.tsv` exists, the session ingest SHALL append to the
lesson journal of `verification/FR-1013`, for each nonzero signal of each
agent, one row with source `waste`, signature `waste:<signal>[:<class>]`
and cost 0, once per agent and signature. `mix lagrange.lessons` SHALL
NOT promote a `waste` row by the row-count and minutes rule of
`verification/FR-1015`. `mix gatehouse.practices.propose` SHALL promote a
`waste` signature to `openspec/lessons.tsv`, appending its rows `open`,
when it covers at least `waste: [promote_share:]` (initial 0.20) of the
agents of the last 28 days and at least `waste: [min_agents:]` (initial
10) agents, and SHALL print each promoted signature with its share. With
`--write` it SHALL also write, for each promoted `waste` signature within
the cap of `LAGRANGE_LESSONS_DRAFTS` (initial 2) `practice-` drafts
created in the week, a maintenance draft
`openspec/changes/practice-SIGNAL-DATE/` holding `.openspec.yaml`
(`status: draft`, `skip_specs: true`, `origin: agent`,
`blast_radius: contained`), a `proposal.md` whose Why holds a metric
evidence block, and a `tasks.md`; it SHALL write no spec and no contract,
change no file but `openspec/lessons.tsv` and the new directory, and
commit nothing. The evidence block SHALL give the share and the agent
count, the sum of the signal, the share of each of the last four weeks,
the practice version and `since` in force for the signal, the verdict of
`mix gatehouse.practices.effect`, and the counts of agents warned and of
those that still ended with the signal. When the verdict is
`ineffective`, the draft's task SHALL replace the practice with a check
that is not a Markdown file. The orchestrator skill SHALL tell the
orchestrator to record a person's correction with `mix lagrange.lessons
add --source agent-correction`.

#### Scenario: rows by agent and signature {#verification/FR-1144/S1}
- **GIVEN** a repository with `openspec/lessons.tsv` and an ingest of two agents with `reread` and one with `reread` and `poll`
- **WHEN** the ingest runs twice
- **THEN** the journal holds three `waste:reread` rows and one `waste:poll` row, each with cost 0, and no more after the second run

#### Scenario: no ledger, no rows {#verification/FR-1144/S2}
- **GIVEN** a repository without `openspec/lessons.tsv`
- **WHEN** the ingest runs over the agents of S1
- **THEN** the journal gains no row

#### Scenario: the row-count rule does not apply {#verification/FR-1144/S3}
- **GIVEN** a journal with five `waste:poll` rows and nothing else
- **WHEN** `mix lagrange.lessons` runs
- **THEN** `openspec/lessons.tsv` is unchanged

#### Scenario: a common habit is promoted by share {#verification/FR-1144/S4}
- **GIVEN** 30 agents in the window, 7 with `waste:reread` rows and 4 with `waste:poll` rows
- **WHEN** `mix gatehouse.practices.propose` runs
- **THEN** `waste:reread` is promoted and printed at 0.23, `waste:poll` is not although it has more than three rows, and `openspec/lessons.tsv` gains the seven `waste:reread` rows

#### Scenario: too few agents promote nothing {#verification/FR-1144/S5}
- **GIVEN** 8 agents in the window, all with `waste:reread` rows
- **WHEN** `mix gatehouse.practices.propose` runs
- **THEN** nothing is promoted, and the output says `8 of 10`

#### Scenario: the default run writes no change {#verification/FR-1144/S6}
- **GIVEN** the promoted signature of S4
- **WHEN** `mix gatehouse.practices.propose` runs without `--write`
- **THEN** `git status` shows only `openspec/lessons.tsv` changed, and no change directory is created

#### Scenario: the draft carries the evidence {#verification/FR-1144/S7}
- **GIVEN** the promoted signature of S4, a practice row for `reread` at version 2 with `since` 2026-10-20 and verdict `effective`, and 5 warned agents of whom 2 still ended with the signal
- **WHEN** `mix gatehouse.practices.propose --write` runs
- **THEN** `openspec/changes/practice-reread-DATE/` holds the maintenance metadata and no `specs/` or contract, its proposal holds 0.23, 7 of 30, the four weekly shares, `version 2`, `2026-10-20`, `effective` and `5 warned, 2 still`, and nothing is committed

#### Scenario: an ineffective practice gets a check {#verification/FR-1144/S8}
- **GIVEN** the setting of S7 with the verdict `ineffective`
- **WHEN** `--write` runs
- **THEN** the draft's task names replacing the practice with a hook, lint or gate step and says a Markdown file is not a check

#### Scenario: the weekly cap holds {#verification/FR-1144/S9}
- **GIVEN** three promoted `waste` signatures and one `practice-` draft created this week, with the cap of 2
- **WHEN** `--write` runs
- **THEN** it writes one draft and names the other two on one line each

#### Scenario: the skill states where a correction goes {#verification/FR-1144/S10}
- **GIVEN** the orchestrator skill's files
- **WHEN** the plugin test reads them
- **THEN** together they hold `mix lagrange.lessons add --source agent-correction`
