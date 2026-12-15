## Context

See proposal.md, Why. Claims (`coding-loop/FR-402`) and contract locks (`coding-loop/FR-016`) decide what runs side by side; the land queue already lands one branch at a time.

## Decisions

- **D1. Change-relative only on evidence.** A path is read as the change's own only when its first segment is a known part of a change directory or an entry of that directory, and is no entry of the repository root. *Alternative:* every path whose first segment is no root entry. Rejected: a task may name a file a new top-level directory will hold (`packages/x` in a fresh root), which must stay root-relative.
- **D2. A glob claims its directory.** `lib/a/**` claims `path:lib/a`, so it conflicts with `lib/a/b.ex` by the prefix rule. A path that starts with a wildcard claims nothing.
- **D3. Drop the migration lock, keep the shape lock.** Two changes on one resource still wait on `shape:`; changes on different resources write different migrations and snapshots, and the landing is serial. *Alternative:* take the lock at landing only (FR-016's second sentence). Rejected for now: the land queue is already serial, so the lock would add a wait and no order.
- **D4. Structure before words in `cause/1`.** The waiting reasons the watch writes have fixed prefixes; match them first so a holder path or a change name never reads as a cause word.

## Forward review

### Related changes

- `claim-no-path-lock-on-a-union-merge-file` (`coding-loop/FR-2050`): the same claim derivation; this change narrows which paths it reads, not which files it skips.
- `start-a-loop-when-a-change-is-approved` (`coding-loop/FR-016`): its SCR-002 replaces the migration lock.
- `name-the-lock-holder-in-the-seat-alarms` (`coding-loop/FR-10156`): reads the claim causes FR-10155 counts.

### Options

Two-way door: the resolve rule and the lock list are a few lines; putting the migration lock back is one line in `of/2`.

### Load and time budget

One `File.ls` of the root per `claims/2` call and one per change; no new git call.

### Complexity

One private function in `Lagrange.Loop.Locks`, three new branches in `Seat.cause/1`.

### Resource bounds

Bounded by the open tasks of the approved changes, as before.

### Recursion and re-entry

None.

### Failure and degraded mode

A missing change or root directory reads as empty, so a path stays root-relative and keeps its lock: the safe side.

### Security and tenancy

None: claims order runs of one repository.

### Public interface

None new; `Locks.claim/2` and `Seat.cause/1` keep their signatures.

### Observability

The watch's waiting lines name the resolved lock; the seat's idle causes count `claim` where they said `gate_wait`.

### Second and third step

Take a migration lock at landing only if two landings ever conflict on a migration; add `merge=union` rows to RESHER's `.gitattributes` for its roadmap and domains docs.
