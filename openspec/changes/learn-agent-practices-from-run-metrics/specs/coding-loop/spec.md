## ADDED Requirements

### Requirement: `coding-loop/FR-204` - the session ingest counts six waste signals per agent and stores counts only

The session ingest of `coding-loop/FR-168` SHALL, for each transcript it
reads, count: `whole_read`, the `Read` calls with neither `offset` nor
`limit` whose result has more than `waste: [whole_read_lines:]` lines;
`reread`, the `Read` calls of a path already read earlier in the same
transcript with no `Edit`, `Write` or `MultiEdit` of that path between;
`big_result`, the tool results of more than `result_bytes` bytes;
`long_report`, 1 when a subagent's last assistant text is over
`report_bytes` bytes; `poll`, the runs of at least `poll_run` consecutive
`Bash` calls with the same command; and `slow_foreground`, the `Bash`
calls without `run_in_background` whose result came more than
`slow_seconds` after the call or reports a timeout. The initial values
SHALL be 400 lines, 200000 bytes, 4000 bytes, 4 calls and 120 seconds,
settable only in `.gatehouse.exs`. When any count is nonzero it SHALL
append one `agent_waste` event holding the agent id, the session id, the
class and model of the agent's `agent_usage` event, and the nonzero
counts. The event SHALL hold no path, command, file content, result text
or hash, and an ingest of unchanged transcripts SHALL add nothing. A
transcript with a compaction boundary SHALL count as one transcript.

#### Scenario: a whole read over the floor {#coding-loop/FR-204/S1}
- **GIVEN** a fixture transcript with a `Read` of a 900-line file with no `offset` and no `limit`, a `Read` of the same size with `limit` 100, and a `Read` of a 399-line file with neither
- **WHEN** the ingest runs
- **THEN** the agent's `agent_waste` event holds `whole_read` 1

#### Scenario: a reread counts until an edit intervenes {#coding-loop/FR-204/S2}
- **GIVEN** a fixture transcript that reads `a.ex` twice with no edit between, reads `b.ex`, edits `b.ex`, then reads `b.ex` again
- **WHEN** the ingest runs
- **THEN** the event holds `reread` 1

#### Scenario: a read after a compaction counts {#coding-loop/FR-204/S3}
- **GIVEN** a fixture transcript that reads `c.sh`, crosses a compaction boundary line, then reads `c.sh` again
- **WHEN** the ingest runs
- **THEN** the event holds `reread` 1

#### Scenario: results, reports, polls and slow commands {#coding-loop/FR-204/S4}
- **GIVEN** a fixture subagent transcript with one result of 200001 bytes and one of 200000, a last assistant text of 4001 bytes, four consecutive identical `Bash` calls and then a fifth different one, a foreground `Bash` whose result came 121 seconds after the call, and a `Bash` with `run_in_background` whose result came 600 seconds after
- **WHEN** the ingest runs
- **THEN** the event holds `big_result` 1, `long_report` 1, `poll` 1 and `slow_foreground` 1

#### Scenario: no waste, no event {#coding-loop/FR-204/S5}
- **GIVEN** a fixture transcript with no count over a floor
- **WHEN** the ingest runs
- **THEN** the events file holds no `agent_waste` event for it

#### Scenario: counts only {#coding-loop/FR-204/S6}
- **GIVEN** a fixture transcript whose read paths, commands and result texts all contain `SECRET-TEXT-42`
- **WHEN** the ingest runs
- **THEN** the events file does not contain `SECRET-TEXT-42`, any path of the fixture or any 40-hex string, and the `agent_waste` event keys are exactly the id, session, class, model and signal names

#### Scenario: an unchanged ingest adds nothing {#coding-loop/FR-204/S7}
- **GIVEN** the result of S1 to S4
- **WHEN** the ingest runs again
- **THEN** the events file is unchanged

#### Scenario: a floor is a person's setting {#coding-loop/FR-204/S8}
- **GIVEN** `.gatehouse.exs` with `waste: [whole_read_lines: 100]` and the transcript of S1
- **WHEN** the ingest runs
- **THEN** the 399-line read counts too, so the event holds `whole_read` 2

### Requirement: `coding-loop/FR-205` - a versioned practice file names the signal that measures each practice and reaches every loop session and dispatch

`priv/claude_plugin/practices.tsv` SHALL begin with `# version: N` and
hold at most 12 rows of `id`, `signal`, `since` and `text`, where
`signal` is one of the six names of `coding-loop/FR-204`, `since` is a
date, and `text` is at most 140 characters. `mix gatehouse.practices`
SHALL print `practices (version N)` and each row's text on its own line,
and SHALL refuse a file with a row that has no signal, an unknown signal,
a longer text or a thirteenth row. `mix gatehouse.practices --sync` SHALL
write that block between markers in
`skills/lagrange-lane-protocol/references/practices.md`, and `--check`
SHALL fail when the copy differs from the block, and when the file's rows
differ from the base ref's while its version is not higher. The
`SKILL.md` of `lagrange-lane-protocol` SHALL tell the agent to read that
copy before its first task, and `references/lanes.md` of the
orchestrator skill SHALL tell the orchestrator to paste the output of
`mix gatehouse.practices` into each dispatch brief. The file SHALL be a
protected path of the plugin's contract guard. `mix
gatehouse.practices.effect` SHALL print, per row and over the events, the
share of agents with the row's signal in the 14 days before `since` and
in the 14 days from it, and `effective` when the later share is at most
80% of the earlier and `ineffective` otherwise, naming the floors in
force and stating that the comparison is uncontrolled; with fewer than
`waste: [min_agents:]` (initial 10) agents on either side it SHALL print
`n of min_agents` and no verdict.

#### Scenario: the block {#coding-loop/FR-205/S1}
- **GIVEN** a fixture file at version 3 with two valid rows
- **WHEN** `mix gatehouse.practices` runs
- **THEN** it prints `practices (version 3)` and the two texts, and exits 0

#### Scenario: a practice nothing measures is refused {#coding-loop/FR-205/S2}
- **GIVEN** fixture files with a row whose signal is `-`, a row whose signal is `tidy`, a row whose text is 141 characters, and a file of 13 valid rows
- **WHEN** `mix gatehouse.practices` runs on each
- **THEN** each is refused naming the row or the limit, and no block is printed

#### Scenario: the copy follows the file {#coding-loop/FR-205/S3}
- **GIVEN** a fixture file and a stale `references/practices.md`
- **WHEN** `--check` runs, then `--sync`, then `--check`
- **THEN** the first fails naming the copy, and the last passes

#### Scenario: a change carries its version {#coding-loop/FR-205/S4}
- **GIVEN** a base ref whose file is at version 3, and a working file with one text changed at version 3, then at version 4
- **WHEN** `--check` runs on each
- **THEN** the first fails naming the version, and the second passes

#### Scenario: the block reaches the lane protocol and the dispatch brief {#coding-loop/FR-205/S5}
- **GIVEN** the plugin's skills
- **WHEN** the plugin test reads them
- **THEN** `SKILL.md` of `lagrange-lane-protocol` names `references/practices.md`, `references/lanes.md` of the orchestrator skill names `mix gatehouse.practices`, and `references/practices.md` holds every row's text of the shipped file

#### Scenario: an agent cannot edit the file {#coding-loop/FR-205/S6}
- **GIVEN** the plugin's contract guard and an edit of `practices.tsv` by a session whose actor is `agent`
- **WHEN** the guard runs
- **THEN** it denies the edit, naming the path

#### Scenario: a practice that moved its signal {#coding-loop/FR-205/S7}
- **GIVEN** a row with signal `poll` and `since` 2026-10-20, and fixture events with 12 of 20 agents polling before it and 3 of 20 from it
- **WHEN** `mix gatehouse.practices.effect` runs
- **THEN** it prints 0.60 and 0.15 and `effective`, states that the comparison is uncontrolled, and names the floors

#### Scenario: a practice that did not {#coding-loop/FR-205/S8}
- **GIVEN** the row of S7 and fixture events with 12 of 20 agents polling before and 11 of 20 from `since`
- **WHEN** `effect` runs
- **THEN** it prints `ineffective`

#### Scenario: too few agents give no verdict {#coding-loop/FR-205/S9}
- **GIVEN** the row of S7 and fixture events with 6 agents before `since` and 20 from it
- **WHEN** `effect` runs
- **THEN** it prints `6 of 10` and no verdict
