## Context

MEASURED 2026-11-06 on the Lagrange checkout: the test stores under the
common git directory hold 28,256 pass files, 3,116 duration files, 185
skip files and 4 tier files. The quarantine tag appears 9 times, all in
`packages/gatehouse/test/gatehouse/tests/quarantine_test.exs`
fixtures. The seed-repeat raises with the names of seed-dependent tests
and writes nothing. The catch ledger records 1,370 `failed` rows; how
many of them were flakes cannot be told from it.

`record-agent-work-in-one-event-shape` supplies the event file, the
envelope and the no-text rule; this change only adds kinds.

## Decisions

### D1. The test key

A test key is `<app>/<path>:<name hash>`, at most 80 bytes with no
whitespace, the path relative to the app and the name hash the first 12
hex of SHA-256 over the full ExUnit test name. When that form is longer
or holds whitespace, the path is replaced by `~` and the first 12 hex
of SHA-256 over it; when the app name still makes the key too long or
holds whitespace, the app name is replaced the same way
(`~<hash>/~<hash>:<hash>`, 40 bytes). The event file refuses a key
over 80 bytes or holding a space (`verification/FR-1128`), and cutting
the key would merge tests that share a long prefix; a reader maps a
hashed path back by hashing the app's tracked test files, and a hashed
app by hashing each app directory's name (SCR-001). The name itself
is text and stays out of the event; `mix gatehouse.flake.rate` prints
names by reading the test files.

### D2. Writers of `flake`

| Source | When | `data` |
|---|---|---|
| `recorder` | a test fails in a file whose closure key has a recorded pass | test, key |
| `seed_repeat` | `Gatehouse.Tests.Repeat` finds the outcome follows the seed | test, seeds failed, seeds run |
| `load` | `mix gatehouse.flake` fails a test in one or more of its runs | test, runs, runs failed |
| `quarantine_lane` | a quarantined test fails in `Quarantine.report/2` | test |

`step_flake` is written by `Gatehouse.Gates` when a step fails and the
next run of the same gate on the same tree hash passes it with no
change to the tree, keyed by gate and step. It lets the weekly report
remove flakes from first-pass and escaped-defect counts.

### D3. Quarantine with owner and expiry

The tag stays `@tag quarantine: {"owner", ~D[date]}`. `check/2` adds:
an owner that names a change under `openspec/changes/archive/` is
refused as expired, with the fix `name an open change or a person, or
release the test`. Each run of the check appends a `quarantined` event
for a tag it has not recorded (key: test, owner, expiry = date + 14
days), and prints a warning, never a refusal, for a tag whose test has
no `flake` event: a quarantine needs its evidence, but the person who
tags it should not be blocked for a missing row.

`Quarantine.report/2` appends `quarantine_run` with the outcome for
each quarantined test it runs. `mix gatehouse.quarantine` prints, per
tag, owner, expiry, days left, flake count and passes in a row, and
`releasable` after 10.

### D4. Run counts and the rate

The recorder adds one to a per-test counter for the current ISO week in
`<prefix>-runs` beside the durations, one small file per test key and
week, written at the end of the run. `mix gatehouse.flake.rate
[--days 28]` divides flake events by runs per test, and marks a test
flaky by D7. With `--register --owner CHANGE` it appends a
warnings-register row `flake`, `<test key>`, `# owner: <change> until:
<today + 60>` for each flaky test with no row; the owner defaults to
the quarantine's owner when that names a change.

The `warnings` gate step (`verification/FR-1123`) gains `flake` lines,
one per flaky test, so an unregistered flaky test is an unregistered
warning by the register's existing rule.

### D5. A flaky test does not stop a landing it did not come from

In a landing run, when a test fails and the event file holds a `flake`
event for it dated before the lane's first commit, the landing writes
the quarantine tag (owner: the landing's change, date: today) in a
commit of its own on the lane, appends `quarantined`, and runs the
step again without it. Any other failure blocks as today.

### D6. Runs are counted per test per week, outside the event file

Decided (orchestrator, 2026-11-06). The recorder keeps the counter of
D4 in `<prefix>-runs`. Rationale: the suites run thousands of tests per
run; an event per test run would make the event file mostly run rows
and slow every reader, while the rate needs only a count per week.

### D7. Flaky: 2 in 28 days, or 1% over at least 20 runs

Decided (orchestrator, 2026-11-06). Defaults `tests: [flake:
[min_events: 2, rate: 0.01, min_runs: 20, days: 28]]`, which the weekly
report's targets then ratchet. Rationale: two independent flips in four
weeks rule out a one-off; the rate catches a test that flips rarely but
runs often, and the 20-run floor keeps one flip in a few runs from
reading as a high rate.

### D8. A landing passes a failing test only on earlier evidence

Decided (orchestrator, 2026-11-06). The rule of D5: the flake event
must be dated before the lane's first commit. Rationale: such a test
was flaky before the lane existed, so refusing the landing would block
the person's work for a defect the lane did not cause; a test that
first fails on the lane's diff may have been broken by it, and letting
it through would hide a real failure. The quarantine is committed and
owned, so the test stays visible.

### D9. The owner is a handle or an open change

Decided (orchestrator, 2026-11-06). Rationale: a handle keeps today's
tags valid; a change ties the quarantine to work that will fix it, and
once that change is archived nothing is left to fix it, so the tag is
treated as expired.

## Reuse record

## Enforcement

The scenarios of `testing/FR-1083` to `FR-1085` in the `gatehouse`
suite over fixture apps the tests write, with failures driven by a
state the test sets (a file the fixture test reads), never by timing.

## Risks / Trade-offs

- **A counter file per test per week** adds files to a store that holds
  28,256 already. Compaction of `-runs` folds weeks older than 28 days
  into nothing, since only the window is read.
- **D5 commits on the lane.** The commit is the landing's own, named
  `Quarantine <test> for <change>`, so a person reading the lane sees
  it; the alternative of an untracked exclusion would make a gate pass
  on a tree that, checked out fresh, fails.

## Implementation decisions

- **D1's app is the directory of the test file's nearest `mix.exs`**,
  walking up no further than the run's root, and its basename names the
  app. A monorepo package and a single-app checkout then key alike
  (`gatehouse/test/...`), and the key needs no compile-time app list.
- **The recorder marks its flake events live** unless the root is below
  the system temporary directory. The default test mark is set whenever
  ExUnit runs in the VM, which is always true inside a suite, so the
  recorder passes the mark itself; `Gatehouse.Events.below_tmp?/1` is
  exposed for that, undocumented.
- **A failing test is named from its `test_finished` event**, including
  tests a failed `setup_all` invalidates, so each failing test of a
  flipped file is one event. Writing never raises: an unwritten event is
  printed to standard error and the run's outcome stands.
- **`seed_repeat` data is `seeds_failed` and `seeds_run`**, counted
  over the seeded runs that ran a test. The package repeat writes one
  event per test `SuiteChecks.differing/1` finds; the product repeat
  writes one per test that still fails alone under its seed after
  `SuiteChecks.settle/3`, since a test that passes alone is
  load-sensitive and belongs to the `load` writer, not this one.
- **S2's fixture fails in the odd-numbered seeded runs** (by
  `MIX_TEST_PARTITION`) through a stand-in `mix`, because the seeds are
  drawn at random; this fixes the count at 2 of 4 without a test-only
  seed option in the library. The test runs sync, as the pool test
  does, since it replaces the node's lane slot pool.
- **`step_flake` is written where the gate's events are written**,
  `Gatehouse.Catches.record/4`, which `Gatehouse.Gates` calls at the end
  of every gate run; the gates module stays as it is.
- **The tree is HEAD's tree and the tracked diff from it**, hashed to 16
  hex and carried as `tree` on each `gate_step` event. Untracked files
  are left out, so a stray flag file is the same tree and an edit to a
  tracked file is not. No index or object is written to compute it.
- **The previous outcome is the step's last `gate_step` on that tree**,
  not the `gate_run` row. The run row lists blocked steps among the
  failed ones, and a step that was blocked and then ran is not a flake;
  the step row says `failed` only for a step that ran and failed, and
  leaves `gate_run`'s data shape as `verification/FR-1127` fixed it. Only
  lines naming the tree are decoded, so a large event file is scanned,
  not parsed.
- **The owner check and the ledger need the checkout root**: `check/2`
  takes `root:`, which the gate (`main/2`) always passes. Without it the
  check is the pure tag check it was, so a suite outside git is still
  checked and nothing is written to an event file it does not own.
- **An archived owner is a change directory named `<owner>` or
  `YYYY-MM-DD-<owner>`** under `openspec/changes/archive/`, the two names
  the archive gives a change.
- **Only a tag with no other finding is recorded**: a tag that is
  refused, unowned, expired or changed in the diff is fixed first, so
  its owner and expiry are not final yet. A tag already recorded with
  the same test, owner and expiry is not recorded again; a new owner or
  date is a new row.
- **The missing-evidence warning is printed, not returned**, so the
  check's result stays `{:ok, []}` and the gate's line counts do not
  move. The test key is the one the recorder writes: the app is the
  nearest `mix.exs` directory and the name is ExUnit's, `test`, the
  enclosing `describe` and the test's name. A suite with no `mix.exs`
  is keyed under the checkout root, whose name can make the key too
  long for an event; such a row is not written and the error is shown.
- **The lane records only with the checkout root**, as the check does:
  `mix gatehouse.quarantine` passes `root:` to `report/2`; without it the
  lane prints the plain line and writes nothing. Each test's run is one
  `quarantine_run` event (test key, `passed` or `failed`), and a failure
  is also a `quarantine_lane` `flake` event, the D2 writer of that name.
- **Passes in a row count `quarantine_run` events only**, from the last
  `failed` one; a `flake` from another writer is counted in the flakes
  column and does not reset the run. The lane is the place a quarantined
  test runs, so its own outcomes are the evidence for release.
- **The line is** `name (owner, expires <date>, <n> days left, <k>
  flake(s), <p> passes in a row): outcome`, with `releasable` after it
  at 10 or more; a tag with no date prints `no date`.
- **The week is named by its Monday**, `YYYY-MM-DD`, the ISO week's
  first day: it sorts and compares as a date, and a week counts toward
  a window when its Sunday falls inside it. A counter file holds
  `{week, test key, runs}` and is replaced by a rename, as the duration
  files are, so a reader never sees half a file. Two runs of the same
  test finishing at once can lose one increment; the lanes run each
  test file in one lane, so that is rare, and the rate errs toward
  flaky.
- **A run is a test that passed or failed**; skipped and excluded tests
  did not run. The counter is written at the end of the run with the
  durations, from the same per-test map.
- **The window is inclusive**: an event on the day `days` before today
  counts. Test-marked events are left out, as every reader of the event
  file leaves them out.
- **Names are found from the key**: the app is the checkout or the
  directory of a tracked `mix.exs` with the key's app name, and the
  name is the test in the key's file whose full name hashes to it.
  `Gatehouse.Tests.Flake.full_name/3` is the one place that builds the
  full name, for the quarantine ledger and the rate. An unresolved name
  prints the key alone.

## Open Questions

None.
