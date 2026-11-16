## Context

`lagrange-prepush` lists active units, picks a seat from their `.seat` files and calls `systemd-run`, with nothing between the read and the start. `gate-worker.sh` clones `_build/` once into `$TMPDIR/gatehouse-shadow-<key>` and keeps the last output line.

## Decisions

### D1. A `mkdir` lock around the start, a count over every unit

A start holds `$PREPUSH_LOGS/.start.lock.d` (a holder pid inside; the lock of a dead holder, or one with no pid that is older than a minute, is taken over) from the seat decision to the end of `systemd-run`. `flock` is absent on macOS, where the stubbed tests run, and the lock is held for seconds. The free-seat test adds a count: when the active units number `PREPUSH_SEATS` or more, no seat is free, whatever seats they record. The refusal text is unchanged.

Refusing, not queueing, fits `--wait` and `lagrange-green` (a refusal names a running unit; green waits for it and starts again). A queue in the helper would need a drain after each unit.

### D2. Supersede by ancestry, same branch, never main

Each start records its branch in `prepush-<short>.branch`. Under the lock, for a start of a branch other than `main`, each active unit whose recorded branch is the same and whose short sha is an ancestor of the new sha (`git merge-base --is-ancestor`, in that unit's seat clone after fetching the branch) is cancelled through the same function as `--cancel`, with `superseded by <short>` appended to its log. Cancelling frees its seat before the seat decision. Runs queued by a caller are not seen; only active units are.

### D3. A log per key, a clean build after a failure

`gate-worker.sh` writes each run's output to `background/gate.<key>.log` and puts `log` in a failed verdict and in the fallback finding. After a failed run it removes `$shadow/_build`, and `checkout` clones again on the next run.

## Risks

- A cancelled proof of an ancestor never reports; its caller reads exit 130.
- A lock holder that dies between `mkdir` and the pid write leaves a lock with no pid; one older than a minute is taken over, as is one whose pid is dead.

### D4. Light slots beside the gate pool

With the pool at one slot, a light command (`openspec.check`) shared it with a landing precommit and waited over 30 minutes. `light: true` takes one of two ports directly below the gate pool's range, so it neither waits for gate runs nor takes their slots. It still waits behind two other light commands, because it compiles stale dependencies. `mix gatehouse.openspec.approve` is not wrapped; `openspec validate` is a separate CLI and takes no slot.
