## Context

See proposal.md, Why. The fleet file already names the primary and the chain (`deployment/FR-2042`); the hook and the claim remote must read it instead of a row's own `forward:` or a remote set by hand.

## Decisions

- **D1. One source for the list.** The template reads the derived list, so the fleet file is the only place a forward is added or removed.
- **D2. Claims have one home.** The primary is the only mirror that never refuses a lane, so `refs/claims/*` and `refs/ids/*` go there; a target stays closed (`deployment/FR-2043`).

## Risks / Trade-offs

- [A hand-set remote differs from the derived one] -> the converge replaces it and prints the change.
- [The primary is down] -> a claim take fails as today and the loop retries on its tick.

## Forward review

### Related changes

- `declare-the-git-primary-and-guard-its-forward-targets` (approved): names the primary and the guard; this change reads both.
- `forward-each-mirror-as-declared` (approved): the per-row `forward:` stays an override for hosts outside the fleet.
- `prove-main-on-each-move` (approved): starts the proof of a forwarded main.

### Options

Two-way door: roles and remotes revert on the next converge.

### Load and time budget

One extra push destination per mirror, as many as the fleet names.

### Complexity

One derived list and one derived remote.

### Resource bounds

Forwards are bounded by the fleet's host count.

### Recursion and re-entry

A converge twice renders the same hook and sets the same remotes.

### Failure and degraded mode

A forward that fails writes `forward.state` as today and does not block the push.

### Security and tenancy

No new credential: the forward keys are the existing per-repository keys; the guard stays closed.

### Public interface

None new; the fleet file's `primary:` and its chain decide.

### Observability

The converge prints each mirror's forward list and each removed target.

### Second and third step

None.
