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

A test is keyed by `<app>/<path relative to the app>:<test name hash>`,
the hash being the first 12 hex of SHA-256 over the full ExUnit test
name. The name itself is text and stays out of the event; `mix
gatehouse.flake.rate` prints names by reading the test files.

### D2. Writers of `flake`

| Source | When | `data` |
|---|---|---|
| `recorder` | a test fails in a file whose closure key has a recorded pass | test, key |
| `seed_repeat` | `Gatehouse.Tests.Repeat` finds the outcome follows the seed | test, seeds failed, seeds run |
| `load` | `mix gatehouse.flake` reproduces a failure under load | test, hypothesis key |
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
flaky by proposal Q2. With `--register --owner CHANGE` it appends a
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

## Reuse record

- `Gatehouse.Events.append/4` and its context and hygiene
  (`record-agent-work-in-one-event-shape`).
- `Gatehouse.Tests.Store.beside/2`: the `-runs` store's place.
- `Gatehouse.Tests.Recorder`: already sees every test outcome and the
  closure key; it gains the counter and the flip check.
- `Gatehouse.Tests.Quarantine.tags/1`, `check/2`, `report/2`.
- The warnings register's row format and key rule
  (`verification/FR-1123`).
- Considered: ExUnit's `--repeat-until-failure` for the rate (rejected:
  it is a reproduction tool, not a count of real runs).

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

## Open Questions

The proposal's Q1 to Q4, each with a recommended answer.
