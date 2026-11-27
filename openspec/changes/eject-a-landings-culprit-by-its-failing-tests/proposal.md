## Why

The owner, 2026-11-27 (translated): "Maybe there is no point in splitting a train; it would be more efficient to find
the specific change and commit."

The owner, 2026-11-27 (translated): "Do we really need a FULL run, or should the system find the affected tests
correctly, with full runs once a day?"

Owner decisions, 2026-11-27, both taken by the orchestrator from these answers:

- No full run per landing. The whole proof runs nightly (`lagrange-green-full.timer`, 03:00 MSK, `deployment/FR-295`)
  and in idle time on the check host. Landings are proved by the selection of changed files. The selection's recall is
  measured, and each nightly red that the selection missed becomes a fix of the closure rules (runtime inputs: config,
  migrations, `priv`, test support, the DSL).
- Splitting a red train is the fallback only. The first move is to eject the culprit entry by its failing tests, and a
  nightly red is searched over the landings since `green` with only the failing tests.

A red train of more than one entry is bisected today: its entries split into halves, each half gates again, a red half
of more than one entry splits again. The gate already knows more than "red": it reruns each failed test alone and prints
"fails alone: TEST (LANE)" or "passes alone N times, failed under load" (`testing/FR-1006`,
`openspec/specs/test-isolation/spec.md:610`; the text at `packages/gatehouse/lib/gatehouse/tests/lanes.ex:850` and
`packages/gatehouse/lib/gatehouse/tests/lanes.ex:751`), and Gatehouse selects tests by a static closure: `mix
gatehouse.affected --since REF --explain` lists each test file whose closure holds a file changed between REF and the
working tree, with the changed file that selects it (`packages/gatehouse/lib/gatehouse/tests/affected.ex:77`, the diff
read at `packages/gatehouse/lib/gatehouse/tests/affected.ex:346`, the causes from `Closure.affected_in/3` at
`packages/gatehouse/lib/gatehouse/tests/closure.ex:437`). So the lander can ask, per entry, whether that entry's own diff
is in the closure of the test that failed, before it spends a gate on halves.

Measured (MEASURED: the stopgap `~/orch/trainq.sh` events log and gate logs since 2026-11-26, copies in
`~dev1/lanes/trainpipe-1127-work/evcopy`; the closure on 130 by the lane culprit-1127,
`~dev1/lanes/culprit-1127-work/measure`):

- Of the 7 Lagrange reds of a train of more than one entry that have a gate log, 2 (train56-1126, train62-1126) had tests
  that failed alone. The other 5 failed in steps that run no test rerun (test_put_env, loop.rehearsal twice, sobelow, an
  affected run with items not started); they keep the bisection.
- For both, the closure computed on the train's merged tree named exactly one entry, the one the bisection later held
  alone:

| train | entries | failing tests (alone) | closure hits | held by the bisection | closure time on 130 |
|---|---|---|---|---|---|
| train62-1126 | supersede-1126 (49 files), archdrafts-1126 (47 files) | lagrange_loop state_reporter_test.exs | supersede (via gatehouse_openspec land.ex); archdrafts selects 42 of 2069 tests, not it | supersede-1126 (train63, red alone) | 239 s (selections 206 s and 13 s) |
| train56-1126 | livefix8-1126 (83 files), greenfix-1126 (6 files) | gatehouse heavy_abandon_test.exs, lagrange_loop host_idle_test.exs | livefix8 both (a migration, a global file: 2067 of 2067 tests; backoff.ex); greenfix selects 4, neither | livefix8-1126 (train58, red alone) | 257 s (selections 225 s and 17 s) |

- What the bisection cost there: train56 red at 12:59Z, the innocent greenfix landed at 14:25Z (86 min, and train58's
  66 min gate only to prove livefix8 red); train62 red at 17:09Z, the innocent archdrafts landed at 20:36Z (207 min, and
  train63's 105 min gate only to prove supersede red). With the closure the culprit is known in about 4 min and the rest
  gates once.
- Sandbox, the trainpipe-1127 input (8 entries, one red lane whose test fails alone, trains of 3, 1 s per minute, the
  measured gate lengths, the closure at its measured 4.3 min): the stopgap with the trainpipe behaviours lands the 7 green
  entries in 141 min with 7 gates (173 gate minutes on 178); with the culprit search by closure in 91 min with 4 gates
  (101 gate minutes): 50 min (35 %) and 3 gates less. When the closure is ambiguous and a focused run decides (10 min a
  run, ASSUMED: the `test:` route is not on 178 yet), 112 min with 4 gates; when neither decides, the halves as before
  plus the closure step: 145 min.

The nightly whole proof of `deployment/FR-295` (`openspec/specs/deployment/spec.md:1338`) writes
`lagrange-green-failed` and leaves `green` when the tip fails (`openspec/specs/deployment/spec.md:1377`), and a person
reads the log to find which landing broke main; the same failing-test search finds it from the commits since `green`.

The closure is a static selection: when a red is pinned on an entry by running its tests (focused) or by elimination
(interaction) and that entry's diff was not in the failing test's closure, the precommit and prepush selections of that
entry would also have skipped the test. Today nobody counts those misses, and with the owner's decision above (no full
run per landing) the misses are the only way a wrong selection becomes visible.

## What Changes

- **The lander ejects a red train's culprit by its failing tests (`coding-loop/FR-1586`).** A train of more than one
  entry whose prepush is red with tests that failed alone (class real: not every failed test passed alone, not a harness
  exit, not red on the base at that seat) is not bisected first. On the train's merged tree the lander computes, per
  entry, the selection of that entry's diff alone: `mix gatehouse.affected --since REF --dry-run --explain` in a scratch
  worktree on the host that forms trains, REF being the merged tree with the entry's changed files (its commits in the
  train against the train base) put back as the base has them. Nothing runs tests there. Exactly one entry whose
  selection holds a failing test is held with step `prepush`, the tests and the attribution `closure`; the other
  entries form the next train at once, before the queue. The queue forms no train while the search runs, for at most a
  bound (20 min).
- **Several or none: focused runs, then interaction, then halves (`coding-loop/FR-1587`).** When several entries hit,
  or none, and the check host offers a focused test route, the lander runs only the failing tests on each candidate
  merged alone on the train base, two at once, a run beside a running prepush only when the capacity rule of
  `pipeline-the-next-train-behind-the-one-in-flight` admits it. A candidate red alone is held (`focused`); when every
  candidate is green alone, the later in queue order is held (`interaction`), as merge queues do, and the rest re-forms
  (a second interaction red repeats the step). A run that cannot judge, or no route: the bisection of
  `coding-loop/FR-456`, as `keep-one-train-in-flight` words it
  (`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:53`), which stays the fallback.
- **The nightly whole proof names the commit (`deployment/FR-1585`).** When the nightly whole proof of
  `deployment/FR-295` fails with tests that failed alone, `lagrange-green` runs only those tests on the first-parent
  commits between `green` and the tip (a bisection over landings, each step one focused run), names the first commit
  where they fail and the train and entries that landed it, writes them beside `lagrange-green-failed`, and files one
  repair item to the loop for that change: the failing tests, the commit, the log, so a loop run repairs what that
  landing broke (the repair shape of `coding-loop/FR-005`, `openspec/specs/coding-loop/spec.md:263`). A test that
  passes on every commit since `green` is reported flaky, no item.
- **The selection-miss metric (`coding-loop/FR-1588`).** Every attribution by `focused` or `interaction` whose entry's
  closure did not hold the failing test, and every nightly red whose tests the landing's own selection skipped, appends
  a row "date, repository, entry, test, changed files" to the lander's selection-miss record, and the landing report
  prints, per week and repository, the attributions by kind and the miss count. Target: selection recall of the closure
  at least 99 % (misses per attributed failing test, over 30 days), and every miss row answered within two days by a
  closure fix (a missing edge: a runtime read, a config, a migration, `priv`, test support, the DSL) or a recorded
  reason. These rows are the input for improving the closure. Baseline (MEASURED, the two reds above): 0 misses for 3
  failing tests, too few to set the target from data; the 99 % is a starting bound to revisit after 30 days of rows.

No change adds a full run per landing. The nightly run (`lagrange-green-full.timer`, `deployment/FR-295`) and idle-time
runs on the check host are the full proofs; this change adds to them only the search for the culprit commit.

## Spec change request (on the bisection rule of `coding-loop/FR-456`, approved; not filed here)

`keep-one-train-in-flight` words the bisection as the way a red train decides which entries are held
(`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:53`: "after which its bisection SHALL decide which
entries are held"). `coding-loop/FR-1586` and `coding-loop/FR-1587` decide first by the failing tests and bisect only
as the fallback. The SCR adds "unless `coding-loop/FR-1586` or `coding-loop/FR-1587` named the entry" to that sentence.
This lane edits no approved text; the SCR is a person decision, filed with the first task that needs it.

## Impact

- The stopgap already carries `coding-loop/FR-1586`, `coding-loop/FR-1587` and `coding-loop/FR-1588`
  (`~dev1/lanes/culprit-1127-work/trainq-next4.sh`, switch `TRAINQ_CULPRIT`, sandbox tests c1 to c6); this change moves
  them into the lander so the stopgap can retire.
- Cost on 130: one compile of the merged tree in a scratch worktree per attributed red (the measured 206 to 225 s; the
  later selections 13 to 17 s each), about 0.8 GB of copied build for the time of the search; no test runs on 130.
- `lagrange-green` (`deployment/FR-295`) gains the culprit search after a failed whole proof.
- Risk: an entry whose diff touches a global file (a migration, mix.exs, config) selects every test and always hits; two
  such entries make the closure ambiguous (`coding-loop/FR-1587` decides). A test that reads a file the closure does not
  know (a fixture, an env value) misses the culprit: `coding-loop/FR-1587` decides, `coding-loop/FR-1588` records it.
