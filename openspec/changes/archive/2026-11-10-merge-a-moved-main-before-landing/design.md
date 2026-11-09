## Context

See proposal.md, "Why". `Ops.Land` checks the ancestor only after the
gates. `FR-249/S3` (main moved during the gates) keeps holding when main
moves in every round.

## Decisions

- **New requirement, not a delta.** `FR-249` is in an approved change
  that is not archived yet, so a MODIFIED delta has nothing to modify.
  `FR-251` states the new rule; the `FR-249/S3` test moves main in
  every round, which is the case it still describes.
- **Two rounds.** A round is merge `origin/main`, then both gates.
  Two bound the wait to one extra gate run; a third would loop under a
  busy main.
- **Abort a conflicting main merge.** The tree is left clean, the
  paths come from the unmerged index before the abort, and the fix is
  the same merge by hand.
- **Reuse.** The existing `git` helpers and `ancestor` check of
  `Ops.Land`; no new module or option.

## Risks / Trade-offs

- A round's rerun costs a full gate run on a changed tree. The tree
  cache of `mix precommit` skips unchanged steps.
