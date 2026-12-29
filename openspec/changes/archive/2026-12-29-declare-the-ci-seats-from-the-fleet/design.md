## Context

See proposal.md, Why. The fleet file already names the hosts and roles (`describe-the-host-fleet-in-one-file`); the seat list repeated it by hand and drifted.

## Decisions

- **D1. Derive, then override.** The fleet is the default; `ci: [seats:]` stays for per-seat options, as `testing/FR-1456` reads it.
- **D2. Fitness is checked before a run is sent.** A deps fetch probe in the seat check costs seconds; a run lost to missing deps costs minutes of a seat.

## Risks / Trade-offs

- [A repository outside any fleet] -> the old `ci:` list applies unchanged.

## Forward review

### Related changes

- `route-heavy-runs-to-every-check-host-of-the-fleet` (approved): routes over the seats this change derives.
- `answer-a-seat-report-without-compiling` (approved): the seat report the fitness check may share.

### Options

Two-way door: remove the derivation and the hand list applies.

### Load and time budget

One probe per seat per seat check.

### Complexity

One derivation and one probe.

### Resource bounds

Bounded by the fleet's hosts.

### Recursion and re-entry

None.

### Failure and degraded mode

An unreadable fleet file falls back to the hand list and says so.

### Security and tenancy

No host outside the fleet receives code.

### Public interface

None new.

### Observability

The refusal and the unfit line name the host and the reason.

### Second and third step

None.
