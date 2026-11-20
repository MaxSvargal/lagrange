## Context

See proposal.md, Why. The code as of `origin/main` at `8369bcc8e`:

- `Lagrange.Loop.Runner.close/6` ticks the task and matches
  `{:ok, sha} =` on `Worktree.commit/2` (plan, repair) or
  `Worktree.commit_task/3` (task). The stable-part commit of a task and
  the revert commit before a rewrite match `{:ok, _} =` too. Each returns
  `{:error, output}` when the hook refuses, so the runner raises a
  `MatchError`; under the watch's transient unit that is exit 1, which
  `RestartForceExitStatus=75` does not restart, and `ExecStopPost`'s reap
  fails the run (`coding-loop/FR-381`, no ask).
- Parking already has every piece this needs: `Worktree.keep/2` writes the
  working tree with `commit-tree` (no hook runs) to
  `refs/loop/<run8>/<task>` and cleans the worktree; `park_kept/6`
  records the waiting `verdict` event and parks the run with its ask and
  ref; `Runner.answer/4` restores the kept tree, brings the base in
  (`coding-loop/FR-253`) and resumes the coder.
- `Gatehouse.OpenSpec.TaskCommit.message/3` builds the subject; with
  `fix-three-product-lane-tooling-defects-found-on-1115` (landing on
  `land/subject-1120`) its sources are `--subject`, the `{subject:}`
  marker, the closing note's `subject`, then the change's title and the
  task id. RESHER's commit-msg hook forbids Cyrillic anywhere in the
  message (`text: [cyrillic: :forbid]` through `commit-msg-text`).
- `mix lagrange.loop release` has needed no branch under `--force` since
  `2293a06c9`; `claims_test.exs` tests it under `coding-loop/FR-241/S5`.
- `Ops.LoopRehearsal.pending/2` is the workspace's selector for `rehearse
  --stale` (`config/config.exs`): `stale/1` (open changes whose record
  names another lib tree) plus, only when the base resolves and the diff
  against it touches the accounting files, the changes the range names
  whose record is missing or stale. A change with no record that the
  range does not name under the base this run resolves is not selected.
- `Lagrange.Loop.Watch.orphans/3` records `orphaned` (owner, unit,
  result) and fails the loop; `Reap.reap/1` then fails a running run with
  no ask. `Watch.ran/3` restarts a change from its branch only while every
  finished code loop of it was orphaned, stopped, slot-timed-out or a
  platform crash (`coding-loop/FR-015`). A loop that ended `failed` (a
  crash of class `change`, or a failed run) or `stalled` keeps its change
  in `ran`; only `coding-loop/FR-476` frees a stalled one, after the base
  moves. `mix lagrange.loop resume --change NAME` (`coding-loop/FR-436`)
  lifts a change hold and nothing else.
- `Lagrange.Loop.Crashes.class/3` gives `platform` only to the four
  exception types from a Lagrange module and to `:killed`; `unit_class/1`
  to `oom-kill` and `signal`. A `File.Error` with `:enospc`, or a git
  step's "No space left on device", is class `change`.

## Goals / Non-Goals

**Goals:** no run is lost to a refused commit or to its owner's death
while its worktree exists; `rehearse --stale` leaves nothing for the
`loop.rehearsal` step to reject as missing; a failed or stalled change
goes back to the watch on one command; a full disk does not finish a
change; the claim requirement says what the code does.

**Non-Goals:** a new run state or event kind; a different subject rule
than ASCII per product; the product pin (proposal.md, Non-Goals).

## Decisions

### D1. Park on any refused commit, through the existing park (FR-606)

One private `commit_or_park/4` in the runner wraps the five commit sites.
On `{:error, output}` it calls `keep/3` and `park_kept/6` with the ask

```
the repository's hook refused the COMMIT commit of TASK:
  <first 5 lines of the hook's output>
The checked tree is kept at REF. Answer `subject: TEXT` to commit it with
that subject, or say what to change and the coder resumes.
```

and records the `verdict` event with `commit_refused: true`, the reason,
the tree and the base. The loop then continues as after any park. The
stable-part commit's refusal parks the parent task, not the sub-task:
its tree is the parent's work.

Alternatives: retry with the title subject at once (hides a hook that
refuses for other reasons, such as a long line or a formatter, and
retries blind); fail the run with the reason (what the person sees today,
minus the crash, and the checked tree is still lost). Parking keeps the
work and asks once.

### D2. `subject: TEXT` commits the kept tree without a turn (FR-606)

`answer/4` reads an answer matching `^subject:\s*(.+)$` on a run whose
`verdict` event has `commit_refused`. It restores the kept tree; when
`bring_base` merged nothing, the tree is the one the check passed, so it
commits with `TaskCommit` and `subject: TEXT` (1115's option) and runs
`close/6`'s recording without the commit step. When the base moved, the
tree is no longer the checked one, so the answer goes the normal route
with TEXT kept as the subject. A refusal of the answer's commit parks
again (D1). Enforcement: `coding-loop/FR-606/S2` counts the stub agent's
turns and the check's runs.

### D3. The ASCII guard sits in `TaskCommit`, behind an option (FR-607)

`TaskCommit.message/3` takes `ascii: true`; `Worktree.commit_task/3`
passes it. With it, a marker or note subject holding a byte outside
`0x20..0x7E` is skipped and returned in the result's `dropped:` list,
which the runner records in the `closed` event. The lane's
`mix gatehouse.openspec.task_commit` does not pass it, so `--subject` is
used as given and a person sees the hook's refusal. ASCII, not the
product's configured class: the title fallback is always ASCII for a
kebab-case change name, and reading each product's `text:` rules into
the loop costs more than a generic subject. Enforcement:
`coding-loop/FR-607/S1` to `S3`.

### D4. Every missing record joins the selection (FR-608)

`Ops.LoopRehearsal.pending/2` adds `missing_records(root)`: each
directory under `openspec/changes/` except `archive` whose
`.openspec.yaml` is not a draft and which has no `rehearsal.txt`. It does
not depend on `Base.skip/2`, `Base.changes/2` or the accounting test, so
the person's run and the gate's agree whatever base each resolves. The
package's `Lagrange.Loop.Rehearsal.stale/1`, which product hosts run from
`lagrange-prepush`, is not touched. MEASURED 2026-11-20 in this tree:
233 open non-draft changes have a record, 125 have none, 23 are drafts.
One turn rehearses all of them (`coding-loop/FR-351`); the first run
writes 125 files. `coding-loop/FR-389/S4` still holds: its fixture's
only open change without a record is one of its three.

Alternative: pass the gate's base to the command (`--base`), or make
`pending/2` resolve the base the way the gate does. It keeps the set
minimal but leaves the outcome tied to two resolutions agreeing; a
mirror override on the host already makes them differ.

### D5. An orphaned run parks and is resumed once (FR-381)

`Reap.reap/1` gets one more case before `fault`: a run with no ask whose
loop has an `orphaned` event and whose loop worktree exists is kept
(`Worktree.keep/2` to `refs/loop/<run8>/<task>`) and parked with the ask
`the loop's process (owner OWNER) ended while TASK was open; the work so
far is kept at REF and the watch resumes it once`. The `reaped` event
records `to: waiting` and `orphaned: true`.

The watch's tick, after `Reap.reap/1`, takes each waiting run whose
`verdict` or `reaped` event says `orphaned` and that has no `answered`
event by `rule:orphaned`, and starts `mix lagrange.loop answer RUN
"resume" --by rule:orphaned` the way it starts a loop: a transient unit
`lagrange-answer-<run8>` with the same environment and `ExecStopPost`
reap when `systemd-run` is there, otherwise a supervised task in the
watch's node. `--by rule:NAME` makes `Decide` record `answered_by`
`rule:orphaned`, which the steward's metrics already count as not a
person. The change is in `Inbox.waiting/1` while the run waits, and the
answer's `answered` event marks it live (`coding-loop/FR-381`), so
neither `ran/3` nor `in_progress/4` starts another loop of it. After the
resumed task closes, the change continues as `coding-loop/FR-015` and
`coding-loop/FR-346` already decide for its orphaned loop.

Alternatives: let `ran/3` restart a change whose newest loop was orphaned
even after an earlier finished loop (restarts from the branch, so the
checked, uncommitted tree is lost, and it changes FR-015 for every
orphan); answer inline in the tick (blocks the tick for a coder turn).

### D6. `resume --change` hands back the newest failed or stalled loop (FR-609)

`resume_change/1` keeps lifting the hold, then calls a new
`Lagrange.Loop.Handback.hand_back(root, change, by)`. It reads the
change's code loops; when none is live (no outcome, or a live owner by
`Reap`'s test) and the newest ended `:failed` or `:stalled`, it records a
`handed_back` event on that loop with `by`. `Watch.ran/3` adds the loops
with a `handed_back` event to `resumable`, beside `stopped`, so the change
leaves `ran` and `resume_from/4` starts it from that loop's branch in the
watch's own unit (`Watch.unit/4`), with claims, holds and limits as for
any start. The newest loop decides: once a new loop of the change ends
`failed` or `stalled`, that loop has no `handed_back` event, so the
change is back in `ran` and its wait line names `resume --change`. A
handed-back loop does not count towards `@orphan_limit`.

Alternatives: `decide` on an inbox item per failed change (adds an item
kind and an item per failure, where the person already reaches for
`resume --change`); a new `requeue CHANGE` subcommand (a second verb for
"let the watch run it", next to the one `pause --change` already pairs
with); `run CHANGE --from LOOP` (the existing hand path; it runs in the
caller's session and was orphaned with it).

### D7. A full disk is a platform crash (FR-324)

`Crashes.class/3` gets a clause before the default: `:enospc` as the
reason, a struct with `reason: :enospc` (`File.Error`), or an
`Exception.message/1` or exit reason that matches
`~r/no space left on device/i`, is `platform`. `coding-loop/FR-325` then
restarts it after its backoff, at most three times, and
`coding-loop/FR-326` asks a person past that; a disk that stays full ends
in that one ask, not in a change no loop runs again.

## Reuse record

| Candidate | What it does | Adopted |
|---|---|---|
| `Lagrange.Loop.Worktree.keep/2`, `restore/2` | keeps and restores a tree under a ref without hooks | yes, D1 and D5 |
| `Runner.park_kept/6`, `Runner.answer/4` | parks with an ask and resumes on an answer | yes, D1, D2, D5 |
| `Gatehouse.OpenSpec.TaskCommit` with 1115's `subject:` option | builds and makes the task commit | yes, D2 and D3 |
| `Lagrange.Loop.Decide.decide/4` and `answered_by` `rule:NAME` (`AskStream`, `Runner.rule_answered`) | records who answered | yes, D5 |
| `Watch.unit/4` (`systemd-run` with `ExecStopPost` reap) | runs a loop in its own unit | yes, its shape for D5's answer unit |
| `Ops.LoopRehearsal.stale/1`, `open/1`, `draft?/2` | lists open changes and drafts | yes, D4 |
| `Lagrange.Loop.Rehearsal.stale/1` (package default) | the product hosts' selector | no: products' change dirs must not get records |
| `Watch.ran/3` orphan restart (`coding-loop/FR-015`) | restarts a change from its branch | no: loses the uncommitted checked tree (D5) |
| `stopped` in `Watch.ran/3`'s `resumable` (`coding-loop/FR-397`) | starts a stopped change again from its branch | yes, D6 adds handed-back loops beside it |
| `resume --change` and `Lagrange.Loop.Spend.resume/3` (`coding-loop/FR-436`) | the person's "let it run" act and its `--by` | yes, D6 extends it |
| `Crashes.class/3`, `Crashes.decide/4` (`coding-loop/FR-324`, `FR-325`) | classes a crash and backs off a platform one | yes, D7 adds a clause |
| `mix lagrange.loop run CHANGE --from LOOP` | starts a loop by hand from a branch | no: it lives in the caller's session (D6) |
| `coding-loop/FR-526` gate-run reuse | reuses a recorded red check | no: red only; see Open questions |

## Risks / Trade-offs

- [A hook that refuses every commit parks every task] → each park is one
  ask naming the hook's output; `coding-loop/FR-312`'s backoff and the
  inbox show it once per run, and no turn is spent until it is answered.
- [125 new records in one commit] → one turn, one commit; later lib
  changes already rewrite every record (`coding-loop/FR-351`).
- [The orphan resume repeats work a dying process half did] → the check
  runs again before the commit; a second orphan waits for a person.
- [A process killed between `keep` and `park` in the reap] → the run is
  still `running` and the ref holds the tree; the next tick reaps it
  again. A clean worktree with the ref present is parked on that ref, not
  kept again, so the second reap cannot overwrite the work with an empty
  tree.

## Migration Plan

No data migration. Runs failed before this lands stay failed. The loop
host takes the change with its next converge; RESHER's loop takes it when
its `lagrange` pin is raised (proposal.md, Non-Goals). Rollback is a
revert; runs parked by D1 or D5 stay answerable by hand.

## Forward review

### Related changes

- `fix-three-product-lane-tooling-defects-found-on-1115` (approved,
  landing): `coding-loop/FR-237`'s subject sources and the `subject:`
  option D2 and D3 use; a dependency.
- `spread-turns-over-one-loops-accounts` (approved, all tasks done):
  holds `coding-loop/FR-241`, modified here; a dependency.
- `derive-gate-records-on-the-proven-tree` (approved, two open tasks):
  `coding-loop/FR-389`, which FR-608 extends; a dependency.
- `rehearse-a-change-on-the-loop-host` (approved): the host-side
  rehearsal; unaffected, it rehearses one named change.
- `resume-a-loop-a-watch-restart-orphaned` (approved): `coding-loop/FR-015`'s
  restart from the branch; D5 runs before it and leaves it as is.
- `refuse-a-commit-the-hook-cannot-format` (approved): a hook refusal of
  another kind; D1 parks on it as on any refusal.
- `free-the-slots-parked-loops-hold` (approved): what a waiting run
  holds; D1 and D5 park through the same path, so its rules apply.
- `restart-a-loop-that-crashed-on-the-platform` (approved, one open
  task): holds `coding-loop/FR-324`, modified here for D7; a dependency.
- `stop-one-loop-and-hand-its-change-back` (archived): `stop` and the
  `stopped` outcome D6 reuses.

### Options

Two-way door: every part is a code path behind existing states and
events; a revert restores today's behaviour and leaves parked runs
answerable.

### Load and time budget

D1 and D5 add one `commit-tree` and one row update per refusal or
orphan. D4 adds one directory listing and one `.openspec.yaml` read per
open change to each `rehearse --stale`, about 380 reads, under a second.
The first selection rehearses 125 more changes in the one turn that runs
anyway.

### Complexity

D4 is O(open changes), 381 today. D5's tick check is O(waiting runs).

### Resource bounds

D5 starts at most one answer unit per orphaned run, once; each holds one
coder session like any answer, within the slot limits the answer route
already takes.

### Recursion and re-entry

An answer's own refused commit parks again (D1), and an answer unit's own
orphan waits for a person (D5); neither re-enters on its own. A
handed-back change that fails again needs another `resume --change` (D6);
a disk that stays full stops at `coding-loop/FR-326`'s one ask (D7).

### Failure and degraded mode

Without `systemd-run` the D5 answer runs as a task in the watch's node
and ends with it; the run is then reaped `waiting` and waits for a
person. A failed `keep` in D1 or D5 falls back to today's outcome
(`failed`) with the reason in the `reaped` or `verdict` event.

### Security and tenancy

n/a: loop-host bookkeeping in the operator's own repositories; no
secret, tenant or trust boundary moves.

### Public interface

`mix lagrange.loop answer` accepts `--by rule:NAME`; `resume --change`
also hands back a failed or stalled change and says which loop; the answer
`subject: TEXT` on a refused-commit park; `TaskCommit.message/3`'s
`ascii:` option. Existing calls behave as before.

### Observability

Waiting runs whose ask starts `the repository's hook refused`; `reaped`
events with `orphaned: true`; `answered_by` `rule:orphaned` in the
steward's metrics; the proposal's three metrics.

### Second and third step

With commits that cannot crash the runner, the closing path can later
reuse a green check on an answer (Open questions). At 10x open changes
D4's one turn still writes every record at once.

## Open questions

- Should an answer that resumes a run whose kept tree passed a green
  check with an unchanged base reuse that check (`coding-loop/FR-526` is
  red only)? Recommended: not now; measure how often D2 and D5 rerun a
  green check first.

## Evidence

REPORTED 2026-11-20 by the orchestrator from dev1's RESHER loop: run
`ac03ae0f` logged "check passed", then the commit-msg hook's "the message
holds Cyrillic on line 1"; its unit exited 1 and the watch reaped it
`failed` with "no answer resumed it", after about 9 h of CPU. Run
`237ff35e` logged a green check, then `orphaned owner=PID` and `reaped
... to=failed`. `mix lagrange.loop release --force` refused in the
detached `~/loops/resher`. RESHER changes 12, 15, 194 and 195 sit in
`ran` after a loop that ended `failed` or `stalled`; hand-started `run
CHANGE --from LOOP` loops were orphaned; loop `dfd12a73` of 194 crashed on
"no space left on device" and was classed `change`.

MEASURED 2026-11-20 in this repository at `origin/main` `8369bcc8e`, by
reading `runner.ex` (`close/6` and the stable-part and revert commits),
`reap.ex`, `watch.ex` (`orphans/3`, `ran/3`, `stalled/3`), `crashes.ex`
(`class/3`), `resume_change/1` in `mix lagrange.loop`, `ops/lib/loop_rehearsal.ex`
and the commits `2293a06c9` (forced release from a detached `HEAD`) and,
on `lane/train-1120`, `e8dd12dc1` (seven changes rehearsed by hand after
`rehearse --stale` skipped them). RESHER's `mix.lock` pins `lagrange` at
`80f15b1a`, which lacks `2293a06c9`. Records:
`docs/agents/measurements.md`.
