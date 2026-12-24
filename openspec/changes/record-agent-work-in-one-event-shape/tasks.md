## 1. The envelope

- [x] 1.1 Write `verification/FR-1127/S1` to `S4` first in `packages/gatehouse/test/gatehouse/events_test.exs` over a fixture repository with a worktree and a lane context file the test writes; all four are red on `main`, where no events file exists. Then add `Gatehouse.Events` (`path/1`, `context/1`, `append/4`) by design D1 and D2 and call it from `Gatehouse.Catches.record/3`. Verify S1 to S4 and the existing `catches_test.exs`. Oracle: a resolver that reads the main checkout's git directory instead of the worktree's passes S2 and fails S1's change; a writer that raises on a failed append passes S1 and fails S4's exit status.
  Verify: `verification/FR-1127/S1` to `S4` and `catches_test.exs` pass; red before `Gatehouse.Events` existed.
  Fault-injection: packages/gatehouse/lib/gatehouse/events.ex -- lane_file/1 read `--git-common-dir` instead of `--absolute-git-dir`
  Caught-by: packages/gatehouse/test/gatehouse/events_test.exs:37 -- "a gate step carries the lane's context"
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- write_events/4 called `Mix.raise(line)` on a failed append
  Caught-by: packages/gatehouse/test/gatehouse/events_test.exs:90 -- "an unwritable events file changes nothing"
- [x] 1.2 Add `mix gatehouse.events context` by design D2 step 2 and the `gate_run` event at the end of `Gatehouse.Gates.run_gate/3`, with a test in `events_test.exs` that runs a two-step fixture gate and reads one `gate_run` event naming the failed step. Verify that test and the existing `gates_test.exs`. Oracle: a `gate_run` written per step instead of per run gives two events and fails the count.
  Verify: events_test.exs (6 tests) and `gates_test.exs` pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- appended a `gate_run` event per step inside the step loop
  Caught-by: packages/gatehouse/test/gatehouse/events_test.exs:108 -- "a gate run is one gate_run event naming its failed step"

## 2. Hygiene and import

- [x] 2.1 Write `verification/FR-1128/S1` and `S2` first in `packages/gatehouse/test/gatehouse/events_hygiene_test.exs`, S2 as a `stream_data` property over every writer of task 1; both red on `main`. Then add the signature and the text guard of design D4 to `Gatehouse.Events.append/4`. Verify S1, S2. Oracle: a signature over the whole finding fails S1's line-13 equality; a guard that checks only the top-level keys and not `data` fails S2.
  Verify: `verification/FR-1128/S1` and the `S2` property (25 runs over every task-1 writer and a raw append) pass; red before `Gatehouse.Events` existed. The signature and guard landed with task 1.1.
  Fault-injection: packages/gatehouse/lib/gatehouse/events.ex -- signature/1 hashed the whole finding instead of its first line
  Caught-by: packages/gatehouse/test/gatehouse/events_hygiene_test.exs:26 -- "a finding becomes a signature"
  Fault-injection: packages/gatehouse/lib/gatehouse/events.ex -- append/4 passed an emptied map to text_free/1, so `data` went unchecked
  Caught-by: packages/gatehouse/test/gatehouse/events_hygiene_test.exs:49 -- "no input text survives"
- [x] 2.2 Write `verification/FR-1128/S3` and `S4` first in the same file; red on `main`. Then add the `test` mark, `mix gatehouse.events exclude`, `count` and `compact` by design D4. Verify S3, S4. Oracle: an exclusion that deletes the row passes S3's first count and fails its line count of 4; a compaction keyed by day instead of ISO week gives more than one row and fails S4; one that re-aggregates aggregates doubles the count on the second run and fails S4.
  Verify: `verification/FR-1128/S3` and `S4` pass; red before `count/2`, `exclude/4` and `compact/2` existed.
  Fault-injection: packages/gatehouse/lib/gatehouse/events.ex -- exclude/4 rewrote the file without the excluded rows
  Caught-by: packages/gatehouse/test/gatehouse/events_hygiene_test.exs:72 -- "test and excluded events are skipped"
  Fault-injection: packages/gatehouse/lib/gatehouse/events/compact.ex -- group/1 keyed by day of week inside the ISO week
  Caught-by: packages/gatehouse/test/gatehouse/events_hygiene_test.exs:88 -- "old events fold into weekly rows"
  Fault-injection: packages/gatehouse/lib/gatehouse/events/compact.ex -- old?/2 treated `aggregate` rows as foldable
  Caught-by: packages/gatehouse/test/gatehouse/events_hygiene_test.exs:88 -- "old events fold into weekly rows"
  Verify: the test mark follows ExUnit, not `Mix.env()`, so a gate under its preferred `:test` environment writes live events (design, implementation decisions).
  Fault-injection: packages/gatehouse/lib/gatehouse/events.ex -- test_run?/0 returned `Mix.env() == :test`
  Caught-by: packages/gatehouse/test/gatehouse/events_hygiene_test.exs:125 -- "a gate under the test environment writes live events"
- [x] 2.3 Write `verification/FR-1129/S1` and `S2` first in `packages/gatehouse/test/gatehouse/events_import_test.exs` over fixture ledgers the test writes; red on `main`. Then add `mix gatehouse.events import`. Verify S1, S2. Oracle: an import that keys rows by line number adds the shifted rows again after a compaction of the source and fails S2; one that keeps column 7 fails S1.
  Verify: `verification/FR-1129/S1` and `S2` pass; red before `Gatehouse.Events.Import` existed. S2 also imports after the source dropped its first row.
  Fault-injection: packages/gatehouse/lib/gatehouse/events/import.ex -- id keyed each row by its line number and content instead of its content and occurrence
  Caught-by: packages/gatehouse/test/gatehouse/events_import_test.exs:72 -- "a second import adds nothing"
  Fault-injection: packages/gatehouse/lib/gatehouse/events/import.ex -- catch_row/1 kept column 7 as `message`
  Caught-by: packages/gatehouse/test/gatehouse/events_import_test.exs:46 -- "an import keeps figures and drops text"
  Verify: a ledger row that a gate also wrote as a live `gate_step` (same minute, gate, step and sha) is not imported again.
  Fault-injection: packages/gatehouse/lib/gatehouse/events/import.ex -- import/3 kept ledger rows matching a live event
  Caught-by: packages/gatehouse/test/gatehouse/events_import_test.exs:97 -- "a ledger row a live gate also wrote as an event is not imported"
- [x] 2.4 Run the import once on this checkout, exclude the two smoke-test friction rows of 2026-11-05 with reason `smoke`, and record the imported counts per source as MEASURED in `docs/agents/measurements.md`.
  {no-behavior: data operation and a measurement}
  Verify: `mix gatehouse.events import` printed `events: 69301 imported`; `count --kind refusal` reads 0 and `--with-excluded` 2; MEASURED entry "The first import" in `docs/agents/measurements.md`, which also records 216 ledger rows excluded as `live_duplicate`.

## 3. Sessions

- [x] 3.1 Write `coding-loop/FR-168/S1` to `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs` over fixture transcripts the test writes in the harness's format, never copied from a real session, and a fixture shared with `packages/lagrange_loop/test/lagrange/loop/agent/stream_test.exs` for the dedupe; all red on `main`. Then add `Gatehouse.OpenSpec.Sessions` and `mix gatehouse.sessions ingest` by design D5, and the `prices:` and `prices_as_of:` keys to the schema of `.gatehouse.exs` by design D10. Verify S1 to S5 and the existing stream test over the shared fixture. Oracle: summing usage per line instead of per message gives 300 input tokens and fails S1; pricing an unknown model at zero fails S2's null, and an event without the table's date fails its `prices_as_of`; keying idempotence on the file's size adds a duplicate after a rewrite with the same messages and fails S3.
  Verify: `coding-loop/FR-168/S1` to `S5` pass; red before `Gatehouse.OpenSpec.Sessions` existed. `packages/lagrange_loop/test/lagrange/loop/agent/stream_test.exs` (`coding-loop/FR-168/S1`, new) passes over the shared fixture `packages/gatehouse_openspec/test/fixtures/sessions/subagent.jsonl`. The `prices:` and `prices_as_of:` keys were already in the schema of `Gatehouse.Config`; the table itself is SCR-001, since `.gatehouse.exs` is read-only for this lane.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions.ex -- take/2 keyed usage by line instead of message id, summing every line's usage
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:36 -- "usage is counted once per message"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions.ex -- usd/2 priced a model with no row at 0.0
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:49 -- "priced and unpriced models"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions.ex -- price_table/2 dropped `prices_as_of`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:49 -- "priced and unpriced models"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions.ex -- ingest/2 ignored the messages earlier events hold, as a size key does after a rewrite with the same messages
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:63 -- "idempotent, with a delta for growth"
  Verify: since task 3.2, take/2 lives in `packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions/transcript.ex` and usd/2 and delta/3 in `sessions/figures.ex`; F1 to F4 above still fail S1 to S3 there.
- [x] 3.2 Write `coding-loop/FR-170/S1` to `S4` and `coding-loop/FR-169/S2` first in the same file; red on `main`. Then add the `agent_reliability` event and the person `wait` of design D6. Verify the five scenarios. Oracle: measuring a stall from any line to the next counts the long tool call and fails S4's 1; telling a resume from a nudge by the agent's `finished` flag instead of its last line fails S2 for an agent resumed twice.
  Verify: `coding-loop/FR-170/S1` to `S4` and `coding-loop/FR-169/S2` pass; red before the `agent_reliability` and `wait` events existed (5 of 10 failed). FR-169/S2 ingests twice and finds one `wait`. The ingest now reads in `Gatehouse.OpenSpec.Sessions.Transcript` and computes in `Gatehouse.OpenSpec.Sessions.Figures`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions/transcript.ex -- take/2 measured a stall between any two consecutive lines
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:193 -- "a long tool call is not a stall"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions/figures.ex -- resumes_and_nudges/2 counted a resume by the agent's `finished` flag instead of its last line
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:150 -- "resumes and nudges"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions/figures.ex -- handback_failed/3 ignored a last message without text
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:121 -- "a hand-back with no text fails"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions/figures.ex -- unreported?/2 ignored the `lane_reported` events
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:121 -- "a hand-back with no text fails"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions/figures.ex -- reliability/3 left out a final text ending in a question mark
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:179 -- "questions under a never-ask brief"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions.ex -- record/3 wrote a person `wait` again when its id was known
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:207 -- "a question's answer time"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/sessions/transcript.ex -- answered/4 dropped every answer
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/sessions_test.exs:207 -- "a question's answer time"
- [ ] 3.3 {person: person/001-write-the-price-table.md} A person writes `prices:` and `prices_as_of:` into `.gatehouse.exs` (design D10, SCR-001), since `.gatehouse.exs` is read-only for a lane; until then every `agent_usage` event carries `usd: null`. Verify `mix gatehouse.sessions` prices a transcript of each listed model.
  Deferred: `.gatehouse.exs` is read-only to agents; the keys move under `openspec:` once `declare-gatehouse-settings-in-one-schema` (`gates/FR-041`) lands.

## 4. Waits and person items

- [x] 4.1 Write `coding-loop/FR-169/S1` first in `packages/gatehouse/test/gatehouse/heavy_run_test.exs` through a clock seam added to `Gatehouse.HeavyRun`, the holder released on a state predicate, never a sleep; red on `main`. Then append the `wait` event from `hold/2`. Verify S1 and the existing heavy-run tests. Oracle: a wait measured from the first retry instead of the first attempt reports 3000 and fails; a writer that skips the free lock fails the 0.
  Verify: `coding-loop/FR-169/S1` and the 14 existing heavy-run tests pass (15 of 15); red before `hold/3` took the seams and wrote the event. The event file kept its line count over the run.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- locked/4 measured the wait from the first retry instead of the first attempt
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_test.exs:439 -- "a contended and a free heavy-run lock"
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- waited/3 skipped a lock taken with no wait
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_test.exs:439 -- "a contended and a free heavy-run lock"
- [x] 4.2 Write `coding-loop/FR-169/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_events_test.exs`; red on `main`. Then make `mix gatehouse.openspec.person` append `person_item` events by design D3. Verify S3 and the existing person-queue tests. Oracle: appending `opened` on every run gives two `opened` events and fails S3.
  Verify: `coding-loop/FR-169/S3` passes with the existing person-queue and Mix task tests; red before the queue recorded (no `person_item` event). A run with `--within` records nothing.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex -- record/3 appended `opened` for every listed item on every run
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_events_test.exs:49 -- "person items open and close"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex -- record/3 never closed an item gone from the list
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_events_test.exs:49 -- "person items open and close"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex -- run/2 recorded on a `--within` window too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_events_test.exs:66 -- "a run with its own window records nothing"

## 5. Loop and lane writers

- [x] 5.1 Make `Lagrange.Loop.Runner.record/5` append the envelope rows of design D3 with actor `loop`, and set the `GATEHOUSE_*` variables for the gates it runs. Write the test first in `packages/lagrange_loop/test/lagrange/loop/runner_events_test.exs`: a fixture task run with one turn and one repair gives one `loop_turn` and one `loop_repair` event naming the change and task; red on `main`. Oracle: an envelope row written without the variables has a null task and fails.
  Verify: both tests of `runner_events_test.exs` pass with the 54 other loop tests and the events tests; red before (no `loop_*` event; the gate saw no `GATEHOUSE_CHANGE`). Two `loop_turn` for the repaired task, as design.md records.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- envelope/4 appended without the loop's variables, only the actor
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_events_test.exs:23 -- "a task with one repair gives its turns, the repair and its outcome under actor loop"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- run_check/2 passed no variables to the gate
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_events_test.exs:51 -- "the gate the loop runs carries its change and task"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- envelope/4 left `closed` out of `loop_outcome`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_events_test.exs:23 -- "a task with one repair gives its turns, the repair and its outcome under actor loop"
  Fault-injection: packages/gatehouse/lib/gatehouse/events.ex -- context/2 left `GATEHOUSE_ACTOR=agent` unmapped, so the loop's gates read `unknown`
  Caught-by: packages/gatehouse/test/gatehouse/events_test.exs:178 -- "the diff-check actors name the envelope's"
- [ ] 5.2 When `count-every-refusal-an-agent-meets` and `hand-back-a-lane-after-a-trial-merge` are on the base, call `Gatehouse.Events.append/4` from `Gatehouse.Friction` and `Gatehouse.Verdicts`, and extend `verification/FR-1128/S2`'s writer list with them. Oracle: S2 over the extended list.
  Blocked: `count-every-refusal-an-agent-meets` (0 of 5 tasks) and `hand-back-a-lane-after-a-trial-merge` (0 of 9) are approved but not on the base; `Gatehouse.Friction` and `Gatehouse.Verdicts` do not exist yet.
- [ ] 5.3 When `review-each-diff` is on the base, write `coding-loop/FR-171/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/review_findings_test.exs`, then add the events and `--mark` of design D7. Oracle: a disposition by the finding's message hash instead of its anchor confirms a reworded but unfixed finding and fails S2. {tier: standard}
  Blocked: `review-each-diff` (0 of 11 tasks) is approved but not on the base; there is no `mix gatehouse.review` to add the events to.
- [ ] 5.4 When `start-and-hand-back-a-lane-by-command` and `land-every-lane-through-one-queue` are on the base, make `mix gatehouse.lane.new` write the lane context file of design D2 and append `lane_started`, `lane.report` append `lane_reported`, and the landing queue append `land` and `wait` events on `landing`, each with a test first in that command's test file. Oracle: a lane file written to the common git directory makes two fixture lanes read one context and fails the two-lane test.
  Blocked: `start-and-hand-back-a-lane-by-command` and `land-every-lane-through-one-queue` are not in this repository yet; there is no lane context file from `mix gatehouse.lane.new`, no `lane.report` and no landing queue.

## 6. Gates

- [x] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate record-agent-work-in-one-event-shape --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
  Verify: `mix precommit` exits 0 (its warned rows are the baseline), `mix gatehouse.openspec.ids` reports 0 id collisions and `openspec validate record-agent-work-in-one-event-shape --strict` reports the change valid, on 2026-11-06. 5.2 to 5.4 stay open, blocked on changes not yet on the base.
