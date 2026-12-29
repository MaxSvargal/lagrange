## Context

`coding-loop/FR-241` makes the claim a ref `refs/claims/<change>` whose
claimant is the checked-out branch of the command's `cwd`. The loop's
clone is detached, and a laptop lane has no access to the host's
checkout, so neither can name the lane's branch when they need to.

## Decisions

- **The branch is an argument, not a lookup.** `--branch NAME` replaces
  `rev-parse` as the claimant name, so the command works from any
  checkout, detached or not. Without the flag nothing changes. The name
  must be a valid branch name (`git check-ref-format --branch`) and must
  not begin with `loop:`, the watch's own claimant form; a `freeze/`
  name is left to `lapse-claims-without-a-heartbeat`.
- **A named claim belongs to the name, whatever the host.** `mine?/2`
  compares `claimant on host`. A claim made on the loop host for
  `lane/x` would then never be `lane/x`'s from its laptop. For calls with
  `--branch` the ownership test compares the branch alone. This is the
  smallest rule that lets the lane release what the orchestrator took
  for it. The plain forms keep the host test.
- **No checkout is recorded, so none is tested.** The claim of a named
  branch records no checkout path. `gone?/1` of `Claims` then reads it as
  not gone, as for any claim without a root, and the host rule never
  drops it by guess; `coding-loop/FR-344` ends it when nobody refreshes
  it. Recording the loop clone would make the claim lapse an hour after
  it was made, because the branch is absent there.
- **Listing reuses the reader.** `Claims.read/1` returns the live claims
  as `%{change => holder}`. Status and inbox need branch, host and time
  per claim, so a second function returns the details `IdClaims.info/4`
  already reads; lapsed claims stay out of both, as for the loop.
- **Inbox rows are informational.** A claim is not a decision, so its row
  is addressed to `none`, kind `claim`, and never calls `on_wait`. It is
  in `inbox` because that is the one list a lane and an orchestrator
  both read before they start. Claims the loop holds for its own runs are
  left out: they are the loop's state, shown in `status` already.

## Risks and Trade-offs

- A name typed wrongly claims for a branch that never exists, and it is
  not tested for being gone; the claim lapse and `release --force` end
  it.
- Two hosts holding the same branch name share a claim. Lane names are
  unique per product in practice (`lane/NAME`), and the alternative is
  the unreleasable claim of the incident.
- The claim details come from `ls-remote` and a fetch per claim, as
  `read/1` does; `status` and `inbox` cost one round per claim when the
  remote answers, and print none when it does not.
