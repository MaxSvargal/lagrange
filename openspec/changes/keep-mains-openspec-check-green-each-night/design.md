## Context

See proposal.md, Why. The nightly dependency unit (`deployment/FR-431`) already holds a seat clone at the mirror's `main` tip and the lane and push steps (`coding-loop/FR-804`).

## Decisions

- **D1. Ride the dependency unit.** The same service runs `openspec_check` after `deps_drift`, so no new timer and no second clone.
- **D2. One standing draft.** Repairable findings collect in one draft, `repair-mains-openspec-check`, extended night by night, so a slow approval does not produce a pile of drafts.
- **D3. Classify by the failing step.** The debt step and the citation step are the repairable ones; any other step gets the inbox item only, since its fix needs judgement.

## Forward review

### Related changes

- `catch-dependency-drift-on-main-each-night` (`coding-loop/FR-804`, `deployment/FR-431`): its unit and lane steps are reused.
- `coding-loop/FR-1968` (main record finding): a sibling alert on a different signal.

### Options

Two-way door: dropping the subcommand from the unit stops it.

### Load and time budget

One `openspec.check --all` per repository per night, about a minute.

### Complexity

One module and one subcommand; the lane and inbox code is reused.

### Resource bounds

At most one open draft and one open item per repository.

### Recursion and re-entry

None: the draft's own lane does not run the nightly check.

### Failure and degraded mode

A check that cannot run (no build) opens the item with the run's log; the dependency bump is not affected.

### Security and tenancy

None new: the lane pushes to the server as the deps lanes do.

### Public interface

`mix lagrange.loop openspec_check`; item key `openspec-check:REPO`.

### Observability

The item names each failing step and the log; the draft's Evidence lists each finding with its date.

### Second and third step

Let the loop approve and run the repair draft by a standing rule when it only moves dates or citations.
