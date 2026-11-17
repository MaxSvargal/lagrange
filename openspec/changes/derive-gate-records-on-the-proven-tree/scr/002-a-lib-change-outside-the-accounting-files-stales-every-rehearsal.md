# SCR-002: a loop lib change outside the accounting files stales every rehearsal record

Status: accepted

Recommended: accept; key a rehearsal record on the tree of the accounting files `coding-loop/FR-246` already names (`runner.ex`, `prompt.ex`, `status.ex`, `agent/`), not on the whole `packages/lagrange_loop/lib` tree.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: repeat-gap
Criterion: `coding-loop/FR-351` (its `--stale` set), `coding-loop/FR-389`, `coding-loop/FR-390`, and the record key of `coding-loop/FR-246`
Iterations affected: b0216ad8 (dev1 prepush, 2026-11-16) and 17 of 255 dev1 prepush logs with a red `loop.rehearsal`
Cost to date on this criterion: red prepush runs of up to 111 minutes each; one rehearsal turn per stale set

## Current text

`coding-loop/FR-246` (main spec): the record holds "the tree hash of
`packages/lagrange_loop/lib` it ran on", and a `precommit` step fails a
diff that changes `runner.ex`, `prompt.ex`, `status.ex` or a file under
`agent/` "when the change named by the branch carries no `rehearsal.txt`
or one whose tree hash differs from the tree being committed".

`coding-loop/FR-351` (this change): "`--stale` for the set the product's
`loop.rehearsal` step would reject, configured as `config :lagrange_loop,
rehearsal_pending:`, else every open change whose `rehearsal.txt` records
another `packages/lagrange_loop/lib` tree".

## Why the loop cannot satisfy it

The trigger and the key disagree. A rehearsal is required only by a
change to the accounting files, but a record goes stale on any change to
the lib tree. MEASURED 2026-11-16 at `server/main` `d90b69eac`: since
2026-11-01 main's `packages/lagrange_loop/lib` tree moved 95 times on its
first-parent line and the accounting files' tree 58 times; 167 open
changes carry a `rehearsal.txt`. So 37 of 95 moves (39%) staled every
record although none of them changed what a rehearsal proves the loop's
accounting does. Each stale set costs a rehearsal turn in the land or
derive phase, and when the derive turn fails, as in b0216ad8 ("no
rehearsal recorded for ..."), the prepush goes red on `loop.rehearsal`
and, without a stop on a cheap red, runs on for its full wall time.

## Fault layer

Spec

The key is named in the requirement text; the code follows it.

## Proposed replacement

> `coding-loop/FR-246`: the record SHALL hold the tree hash of the
> accounting files, `runner.ex`, `prompt.ex`, `status.ex` and the files
> under `agent/` in `packages/lagrange_loop/lib/lagrange/loop/`, it ran
> on, and the step SHALL compare that hash with the same files' hash in
> the tree being committed. A record that holds a whole-lib tree hash
> SHALL be read as stale once, so every open record is rewritten under
> the new key by the next rehearsal turn.

> `coding-loop/FR-351`: "... else every open change whose `rehearsal.txt`
> records another tree of the accounting files of `coding-loop/FR-246`".
> `coding-loop/FR-389` reads the same.

New scenario: **a lib change outside the accounting files**: GIVEN an
open change with a current record and a diff that changes only
`packages/lagrange_loop/lib/lagrange/loop/land.ex`; WHEN `prepush` runs;
THEN `loop.rehearsal` passes and the record is not stale. WHEN instead
the diff changes `runner.ex`; THEN the record is stale.

FR-246 lives in the main spec, so the change to it rides this change's
delta as a MODIFIED requirement.

## Behavior change?

**YES**

A record stays current across lib changes outside the accounting files.
A lib change that alters the loop's accounting through a file outside the
set (a helper `runner.ex` calls) no longer forces a rehearsal; it did not
force one under FR-246's trigger either, so the gate's catch set is
unchanged, only the record's lifetime grows.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (`proposed/contract.yaml`, the new scenario)
- [x] specs/coding-loop/spec.md (`coding-loop/FR-246` MODIFIED, `FR-351` and `FR-389` wording)
- [x] tasks.md (a task for the key in `ops/lib/loop_rehearsal.ex` `tree/1` and `Lagrange.Loop.Rehearsal`, and the one-time restale)
- [ ] tests for `coding-loop/FR-246/S2` and the new scenario

ESTIMATE, not measured: about 39% fewer stale-record events, so about as
many fewer rehearsal turns in land and derive phases, and fewer red
prepush runs from a failed derive turn.

## Alternatives considered

- Key on every file the rehearsal's scratch run loads (a module closure
  of `mix lagrange.loop run`). Rejected for now: it is nearly the whole
  lib, so it saves little over the whole tree, and it needs the node
  graph of `select-tests-by-the-functions-they-reach`.
- Widen the trigger to the whole lib instead. Rejected: every lib change
  would then need an attended turn, which FR-246 chose not to require.
- Keep the key and only narrow failures (`coding-loop/FR-390`, built).
  Rejected as the whole answer: FR-390 keeps other changes' stale records
  from failing a lane, but the land and derive phases still rehearse them
  on every lib move.

## Decision

By: person (owner)
Date: 2026-11-16
Rationale: accepted as recommended; a rehearsal record is keyed on the tree of the accounting files coding-loop/FR-246 names, not on the whole packages/lagrange_loop/lib tree.
