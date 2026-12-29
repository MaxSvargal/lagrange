## Context

The health pass compares the stamp of each host's gate scripts with the platform commit the host's product pins.

## Evidence

178, 2026-12-29 17:42: `/etc/lagrange/lagrange-source` read `commit a18b21fcd5`, the usage line of `lagrange-lane-gate` named c7f464b9d, and the last three `converge` rows of the verdict stream were green.

## Decisions

- **D1. The paths are those of `lagrange-self-converge`**: `packages/*/priv/ansible/**` and `services.env`. What that script calls no difference is none here.

## Risks / Trade-offs

- [The two path lists drift apart] -> each names the other in its comment; a wrong list gives an alert too many or one landing's delay, never a wrong gate.

## Forward review

### Related changes

- `alert-a-hosts-gate-scripts-that-lag-its-pin` (`coding-loop/FR-2134`): gives the finding; this change narrows it.
- `converge-the-loop-host-from-its-landed-main` (`deployment/FR-12260`): moves the source record alone when no role differs.

### Options

Two-way door: one more question to git. The other way, a new stamp on every landing, would name a commit the scripts were not written from.

### Load and time budget

One `git diff --quiet` per host whose stamp is older than the pin, once a health pass.

### Complexity

One condition.

### Resource bounds

None new.

### Recursion and re-entry

n/a: a read.

### Failure and degraded mode

A git error counts as a difference, so the alert stays.

### Security and tenancy

None: two commits of one repository are compared.

### Public interface

None.

### Observability

The alert closes by itself on the next pass.

### Second and third step

A check host that converges itself, so a true lag needs nobody either.
