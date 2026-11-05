## Why

On 2026-11-06 two orchestrators drove lanes into one Lagrange checkout.
Landing showed three costs:

- **Landings race.** Each orchestrator landed its own lanes by the steps
  of `lagrange-reviewer/references/landing.md`. The compare-and-swap of
  `coding-loop/FR-032` keeps a race from losing a commit, but the loser
  rebases and reruns its whole finish gate, and two finish gates run at
  once on a machine already at its limit. Nothing says who lands next.
- **The suite runs twice per landing, sometimes three times.** The
  landing runs `mix prepush` on the rebased head. When the person then
  pushes `main`, the pre-push hook runs `mix prepush` again on the same
  tree. A lane that pushes its branch for a backup runs `mix
  openspec.check`, which is right, but agents often run a full prepush
  "to be safe" before handing back.
- **Archiving is a separate, forgotten step.** A change whose last task
  landed stays open until someone runs the archive, so the roadmap shows
  it as in progress and its delta is not in the living spec the next
  change reads. When an archive makes a spec larger than its ceiling row
  (`verification/FR-071`), the report notes it and nobody acts until a
  person drafts a split by hand, as `split-the-testing-capability` and
  `split-the-gates-out-of-the-testing-capability` were.

## What Changes

- **One landing queue per repository (`coding-loop/FR-155`).** `mix
  gatehouse.land enqueue` adds a lane's branch to a queue under the
  repository's common git directory, which every worktree and every
  orchestrator on the machine sees. One lander at a time, held by a lock
  with stale recovery, lands the entries first in, first out by the
  steps of `coding-loop/FR-032` and the lane landing, taking its heavy
  run in the `landing` class of `testing/FR-935`. A lane or an
  orchestrator only enqueues; `mix gatehouse.land run` starts the lander
  or returns at once when one is running. A returned entry's findings go
  to the lane's report (`coding-loop/FR-153`). The loop runner lands
  through the same queue.
- **Upstream and push, explicitly (`coding-loop/FR-156`).** With a
  remote configured, the lander fetches before each landing,
  fast-forwards a local base that is only behind, and stops the whole
  queue on divergence until `mix gatehouse.land resume`. It pushes only
  when the person's configuration says `land: [push: true]`, never with
  `--force` or `--no-verify`, and stops on a refused push.
- **Archive on landing (`coding-loop/FR-157`).** When every task of the
  entry's change is ticked, the lander archives the change on the lane's
  branch before the rebase, so one merge carries code and archive. A
  `critical` change lands its code and waits for the person's accept
  before its archive. `mix gatehouse.land --archive-done` sweeps open
  changes that qualify.
- **The push runs the fast checks when the tree passed
  (`gates/FR-003`).** `mix prepush` on a clean checkout whose head tree
  holds a green prepush verdict in the verdict record runs only the fast
  checks. `mix gatehouse.verdict TREE` prints what the record holds.
- **A spec over its ceiling drafts its own split
  (`verification/FR-1113`).** An archive by the lander that leaves a spec
  over its row drafts `split-the-<capability>-spec`, unless an open
  change already declares `splits: <capability>`.

## Non-Goals

- Pushing by default. The person's rule stands: an agent never pushes
  unasked. `land: [push: true]` is that ask, written once by the person.
- Landing across machines. The queue is per repository on one machine.
- Changing the landing's steps. The lander runs the steps
  `landing.md` names; this change decides who runs them and when.
- Splitting a spec. `verification/FR-1113` drafts the proposal; a person
  approves it and a lane writes it.
- Skipping a gate for a tree nobody checked. The fast path needs a green
  verdict for the exact tree being pushed.

## Metric

- Finish gates run in parallel on one repository: up to 2 observed on
  2026-11-06; target 1.
- Full prepush runs per landed change, counting the push: 2 or more
  today; target 1. Counted from the verdict record's prepush entries per
  merge.
- Changes with every task ticked and code on the base but not archived:
  counted by `mix gatehouse.land --archive-done --dry-run`; target 0
  after each sweep.

## Risks and decided questions

- **Q1. Push default.** Decided (orchestrator, 2026-11-06): `land:
  [push: false]` by default. The owner's standing rule is that pushes
  happen only on explicit request; a person who wants the lander to push
  sets it once in their local configuration, not in a tracked file.
- **Q2. A person pushes a tree without a verdict.** Decided
  (orchestrator, 2026-11-06): the hook runs the full `mix prepush`, as
  today. The fast path is an optimisation for trees the lander checked,
  never a weaker gate.
- **Q3. Archive autonomy by blast radius.** Decided (orchestrator,
  2026-11-06): `contained` and `coupled` changes archive on landing;
  `critical` waits for the person's accept in the review record
  (`coding-loop/FR-043`), and the sweep archives it after.
- **Q4. Where the verdict record lives.** It must be under the common
  git directory so a verdict written by a lander in a lane worktree is
  seen by the main checkout's pre-push. Decided (orchestrator,
  2026-11-06): this change requires that, and
  `hand-back-a-lane-after-a-trial-merge`'s record is moved there if it
  is not already.
- Risk: the hook runs `mix prepush` against the working tree, not the
  pushed ref. The fast path keeps that gap, no wider: it compares the
  head's tree on a clean checkout, which is what prepush checks today.
- Risk: a verdict does not cover a changed toolchain (a new Elixir). The
  record stores the Elixir and OTP versions with each verdict and the
  fast path requires them equal.
- Risk: a drafted split may fight a person's own split plan. The draft
  is a draft; the `splits:` key on the person's change stops the next.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-155` to `FR-157`.
- `gates` (created by `share-the-machine-between-heavy-runs-and-agents`
  or `split-the-testing-capability`, whichever archives first): adds
  `gates/FR-003`.
- `verification`: adds `verification/FR-1113`.

## Impact

- `packages/gatehouse_openspec`: new `Gatehouse.OpenSpec.Land` (queue,
  lander lock, steps, upstream, archive, sweep) and `mix gatehouse.land`;
  `Gatehouse.OpenSpec.SplitDraft`; `splits:` read by
  `Gatehouse.OpenSpec.Metadata`.
- `packages/gatehouse`: the verdict record under the common git
  directory, `mix gatehouse.verdict`, and the prepush fast path.
- The loop runner's landing (`review-and-land-a-finished-change`) calls
  the queue.
- Skills: `lagrange-reviewer/references/landing.md` becomes the lander's
  steps; `lagrange-orchestrator/references/lanes.md` enqueues instead of
  landing.

## Consumers

- RESHER and Axonn orchestrators land by the same reference today.
  Cost: one mix task and a configuration key. Escape hatch: the steps of
  `landing.md` stay runnable by hand while no lander holds the lock.
