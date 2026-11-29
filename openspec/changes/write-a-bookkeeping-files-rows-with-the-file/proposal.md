## Why

A tracked bookkeeping file (a lock, matrix, ceiling, snapshot or baseline) needs rows in three places: a `kinds:` glob and a `ratchets:` entry in `./.gatehouse.exs`, and its `merge=bookkeeping` line in `.gitattributes`. Nothing writes them with the file. On 2026-11-25 `lane/derive1-1125` added `packages/lagrange_kernel/test/derived.lock` and `access.matrix`, added the two `kinds:` globs and forgot the other two places, so train33 went red on `bookkeeping.attributes` and `bookkeeping.debt` after 2 h 11 min (design.md, Evidence). Their fixes are edits a person or agent does by reading the finding (`ops/lib/gates.ex:417`, `packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex:57`), although the attribute line is already computed for the message (`packages/gatehouse/lib/gatehouse/bookkeeping/attributes.ex:61`).

`rebuild-the-gates-on-one-check-kernel` (`verification/FR-1320`) will generate the attribute block and the ratchets from the checks' ledger declarations, and delete the check. It has no ticked task. This change is the smaller step that closes the gap until then and is replaced by it.

## What Changes

- `mix gatehouse.bookkeeping --write` writes the missing `.gitattributes` line of each tracked file a `kinds:` glob selects, after the block of the existing bookkeeping lines (`verification/FR-1415`). It changes nothing when no line is missing. The `bookkeeping.attributes` step's fix becomes that command, so `mix gatehouse.fix` and `mix gatehouse.handback --cheap` run it.
- For a tracked ratchet file that no `ratchets:` entry names, the same command appends an entry at the table's end, with the owner the `Change:` trailer of the commit that added the file names, else a refusal that names the file and the line to add by hand (`verification/FR-1416`). It writes no `band:`, `headroom:` or `debt:` value: the entry is `ratchet: :down`, the value the table already uses for new pins.

## Non-Goals

- The `kinds:` globs: a new kind needs a glob, and which kind it is is the author's choice. A tracked file no glob selects stays unseen, as today.
- Generating the `.gitattributes` block from ledger declarations: `verification/FR-1320`.
- A row's owner or end date: `bookkeeping.debt` still asks for them.

## Metric

- Train or lane-gate reds per week whose finding is a missing `.gitattributes` line or `ratchets:` entry: 3 findings on train33, 1 train. Target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gate-lessons`: `verification/FR-1415` and `verification/FR-1416` added.

## Impact

- `packages/gatehouse/lib/gatehouse/bookkeeping/attributes.ex`, a new `mix gatehouse.bookkeeping` task, `ops/lib/gates.ex` (the fix of two steps), `packages/gatehouse/lib/gatehouse/githooks.ex` (the merge driver registered as today).
