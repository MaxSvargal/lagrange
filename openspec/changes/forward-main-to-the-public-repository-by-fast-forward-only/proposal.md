## Why

Lagrange has two trunks today. GitHub `main` (52a94f57d, commits from the
owner's Mac and from server 217) and the mirror's `main` on the loop host
(`/srv/git/lagrange.git` on 130) split at c75688f9c on 2026-11-22: 408
commits exist only on GitHub and 598 only on the mirror (design.md,
Evidence). The lane `lgmerge-1126` now merges them by hand. RESHER has the
same shape: GitHub `vetin-pilot/RESHER_2027_2` and the mirror
`/srv/git/resher.git`.

The approved change `forward-each-mirror-as-declared` makes every mirror
declare its forward and records what each forward sent
(`deployment/FR-467` to `FR-469`), and `land-green-lanes-in-host-trains`
holds `main` back until `green` names it (`deployment/FR-443`). Neither
says what the forward does when the public `main` moved. The hook it
renders pushes every head with a leading `+`
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:53`),
so the first forward after a person installs the key (task 5.1 of that
change) would overwrite GitHub `main` and drop the 408 commits without a
word. This change closes that gap and brings commits made elsewhere into
the one trunk.

The owner approved the proposal on 2026-11-26 (translated: "Yes, apply
them all").

## What Changes

- **The forward moves public `main` and `green` by fast-forward only
  (`deployment/FR-1524`).** The `post-receive` hook pushes
  `refs/heads/main` and `refs/heads/green` without `+`; other heads and
  tags keep today's refspec. A refused update of `main` is recorded in
  `forward.state` as `refused: public moved` with the public commit, and
  the hook writes `forward-diverged` in the mirror. It never forces.
- **Public commits come into the trunk through the mirror
  (`deployment/FR-1525`).** Each watch tick fetches the public `main` of
  every repository row with a forward URL (read only). When it holds
  commits the mirror's `main` lacks, the watch keeps one inbox item keyed
  `public-ahead:REPO`, addressed to the orchestrator, naming both commits,
  the merge base and the count on each side, and pushes
  `train/public-SHA12` to the mirror once, so the host's train merges the
  public commits through its gates (`coding-loop/FR-599`). After that
  train lands, the next forward is a fast-forward and the item closes.
- The same rule holds for every product row; RESHER's row gets it from the
  same template.

## Non-Goals

- Merging the current 408 commits: the lane `lgmerge-1126` does that.
- Installing a forward key or changing who may push to GitHub: a person
  step of `forward-each-mirror-as-declared` (task 5.1).
- Changing the forward of lane, draft or tag refs.
- Refusing pushes on GitHub itself (branch protection is a person's
  setting on GitHub).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-1524` and `deployment/FR-1525`.

## Impact

- `lagrange_host`: the `loop_host` role's
  `templates/post-receive.j2` and its render test.
- `lagrange_loop`: a public check in the watch tick beside the local base
  check of `coding-loop/FR-595`, through `Lagrange.Loop.Git` and
  `Lagrange.Loop.Inbox`.
- Tests: `packages/lagrange_host/test/loop_host_forward_fast_forward_test.exs`
  and `packages/lagrange_loop/test/lagrange/loop/public_ahead_test.exs`
  (new).

The apps touched are `lagrange_host` and `lagrange_loop`; the
`lagrange_host` role is `loop_host`. No resource module is touched.

## Consumers

- RESHER: its mirror row gets the same hook (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2`)
  at the next converge; no file of RESHER changes.
- The orchestrator: the `public-ahead:REPO` item replaces the hand check
  that found the 11-22 split.

Cost: one refspec change and a porcelain read in one hook template, one watch check, one inbox item kind.
Escape hatch: a row with no forward URL is untouched; removing the public check from the tick leaves the forward rule alone.

## Metric

- `public_only_commits`: commits on the public `main` that the mirror's
  `main` lacks, read each tick. Baseline 408 for Lagrange on 2026-11-26.
  Target: 0 within 24 hours of any public push, falsified by a tick that
  reads a nonzero count older than 24 hours.
- Forced updates of public `main` in `forward.log`: target 0.

## Open Questions

- Should `train/public-SHA12` be pushed without a grant? Options: (a)
  push it at once, the train's gates judge it; (b) only open the item and
  let the orchestrator push it. Recommendation: (a), the train is the gate
  and the item names it either way.
- Should lane heads also stop being forced? Options: (a) keep `+` for
  every head except `main` and `green`; (b) drop `+` everywhere.
  Recommendation: (a), lanes are rewritten by design and GitHub holds no
  one else's lanes.
- Before the first forward with a key: check `git merge-base
  --is-ancestor 52a94f57d main` on the mirror. Recommendation: make it the
  verify step of task 5.1 of `forward-each-mirror-as-declared` through
  this change's task 3.2.
