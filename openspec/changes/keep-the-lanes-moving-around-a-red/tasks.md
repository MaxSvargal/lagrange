## 1. Baseline

- [ ] 1.1 {no-behavior: measurement; its result edits design.md Evidence} Read the dev1 prepush logs (`~/loops/logs/prepush-*.log`, read only) of the last 7 days. For each Lagrange suites run with a second pass after tests that passed alone, record the seconds from the first lane failure to the second pass's start (the drain), the second pass's wall, and the idle cores the progress lines print in the drain. For each run whose first lane started more than 60 s after the step's start, record the progress lines before it. Record the counts and seconds with `MEASURED <date>` in `docs/agents/measurements.md` under this change, and fill design.md, Evidence. Verify the row names every such run the logs hold. {tokens: 15000} {tier: standard}

## 2. Resume after an at-once rerun (`testing/FR-1423`)

- [ ] 2.1 Write `testing/FR-1423/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/lanes_resume_after_alone_test.exs` over the stub lanes of `packages/gatehouse/test/gatehouse/lanes_stop_queue_test.exs` (`testing/FR-1328`), with a stub test whose result depends on whether it runs alone and a stub lane held for 30 s. S1 is red on the base, where the third lane starts only after the second ends. Then pause admission and run `retry_failures/5` at once in a slot (design D1), resume in the same pass when all pass (D2), and fall back to the stop, the withdrawal and the after-drain reruns otherwise (D3, D4). Verify S1 to S3, `lanes_stop_queue_test.exs`, `packages/gatehouse/test/gatehouse/tests/red_stop_test.exs` (`testing/FR-1302`) and `risk_order_test.exs` (`testing/FR-1073`). Oracle: a runner that resumes without rerunning fails S2; a runner that keeps the second pass fails S1's "no directory is compiled twice". {tokens: 60000} {tier: standard}

## 3. Name the phases before the first lane (`testing/FR-1424`)

- [ ] 3.1 Write `testing/FR-1424/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/lanes_start_phases_test.exs`, with stub selection, build and directory compiles held for set times. S1 is red on the base, whose progress line names no reason. Then add the four marks, the report line and `waiting_for` to the progress line (design D5). Verify S1, S2, `live_admission_test.exs` and `idle_admission_test.exs`. Oracle: a report that prints the marks as times since the previous lane, not since the step's start, fails S2's sum. {tokens: 35000} {tier: standard}
- [ ] 3.2 {no-behavior: measurement and follow-up note} After 3.1 reaches dev1, read the phase lines of 10 Lagrange suites runs whose first lane started more than 60 s after the step's start. Record them with `MEASURED <date>` in `docs/agents/measurements.md` and name, in design.md D6, the phase that dominates and the follow-up change that will cut it. Verify the 10 rows' phases add up to within 10 s of each run's time before its first lane. {tokens: 10000} {tier: standard}
- [ ] 3.3 {no-behavior: docs} After 3.1, describe the progress line's waiting reasons and the phase line in `docs/agents/gates.md`. Verify `mix precommit` passes `doc_links`. {tokens: 5000} {tier: standard}

## 4. Measure

- [ ] 4.1 {no-behavior: measurement} After 2.1 reaches dev1, record for the first 4 Lagrange suites runs whose failures all passed alone the seconds from the first failure to the step's end, as task 1.1 does. Record them with `MEASURED <date>` beside 1.1 and compare them with proposal.md, Metric. Verify the row is there. {tokens: 10000} {tier: standard}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate keep-the-lanes-moving-around-a-red --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
