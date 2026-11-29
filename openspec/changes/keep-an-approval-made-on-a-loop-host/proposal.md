## Why

`mix lagrange.loop approve CHANGE` commits the approval on whatever `HEAD`
the checkout has and pushes nothing
(`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1517`). A loop
host keeps each loop checkout detached at the mirror's row branch
(`deployment/FR-253`, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:69`),
so an approval made there lands on a detached `HEAD` that no ref holds,
and the next converge checks out the mirror's branch over it. The approval
is then gone without a word, after the person waited for it.

The same checkout also lies about it in the meantime. `mix lagrange.loop
status` and the orchestrator's digest list approved changes from the
checkout's own tree (`packages/lagrange_loop/lib/lagrange/loop/status.ex:491`,
`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex:285`, both through
`Lagrange.Loop.Watch.approved/1` at
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:612`), while the watch starts
loops only from the base commit. So the person sees `Approved:` for a
change that no loop will ever start. The measurements are under
`## Evidence`.

## Evidence

MEASURED 2026-11-22 00:40 MSK on dev1, RESHER loop checkout `~/loops/resher`
(detached `HEAD` at the mirror's `main`, kept by the loop_host role):

- Three `mix lagrange.loop approve CHANGE` runs committed `a548ee90`,
  `c470bfd0` and `ac50e637` onto the detached `HEAD` and pushed nothing.
- No branch or remote held the three commits. The coordinator saved them by
  hand as the mirror's `draft/approve-1122` before the next converge.
- Each approve took about 10 minutes, waiting on the checkout's shared
  build lock. That wait is `coding-loop/FR-509`'s and is not specified
  again here.

## What Changes

- **`coding-loop/FR-730`: approve on a detached `HEAD` lands on a named,
  pushed branch.** The approval commit goes on `approve/<sha8>`, is pushed
  to the base's remote, and the checkout goes back to the commit it was on.
  The output names the branch, the remote and the command that lands it
  (`mix gatehouse.land enqueue approve/<sha8>`, `coding-loop/FR-155`). A
  failed push keeps the branch locally and prints the push to retry.
- **`coding-loop/FR-731`: the approved lists read the base.** `status` and
  the orchestrator's digest list what the base commit holds approved. An
  approval only the checkout holds shows as `approved here, not on BASE`
  with its commit. The watch keeps starting loops from the base only; a
  scenario now guards that.
- **`coding-loop/FR-732`: approve refuses where it cannot push.** On a
  detached `HEAD` whose base names no remote, approve refuses before it
  decides or commits anything, and prints the command to run in a checkout
  that can push.
- **`deployment/FR-523`: a converge keeps a commit only a detached `HEAD`
  holds.** Before it moves such a checkout, the loop play writes
  `refs/kept/<sha12>` at the commit and prints a `warning:` naming it. This
  is the net under every other way a commit gets there.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| The 10-minute wait on the build lock | `coding-loop/FR-509` |
| A clean checkout is detached at the mirror's branch | `deployment/FR-253` |
| The unit restarts after a converge moves code | `deployment/FR-284` |
| One approval per draft, the first act wins | `coding-loop/FR-206` |
| An approval needs a proposed contract | `verification/FR-1187` |
| The landing queue | `coding-loop/FR-155` |

## Non-Goals

- Approving straight onto the mirror's `main`. An approval still lands
  through the queue and its gates, like any other commit.
- Changing approve on a checkout that is on a named branch. A person's own
  checkout keeps today's commit, and pushing it stays the person's call.
- Making approve faster. The build lock wait belongs to `coding-loop/FR-509`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: FR-730, FR-731 and FR-732 are added.
- `deployment`: FR-523 is added.

## Impact

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: the approve path,
  which the MCP `approve` tool also runs.
- `packages/lagrange_loop/lib/lagrange/loop/status.ex`,
  `orchestrator.ex` and `watch.ex`: the approved lists read a base view.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml`: the
  kept ref before the detach.
- No resource or migration changes.

## Metric

- Approvals lost on a loop host: 3 of 3 on 2026-11-22, target 0. Counted
  as approval commits on a loop checkout that neither a mirror branch nor
  `refs/kept/*` holds after the next converge.
- `Approved:` rows that the base does not hold approved: target 0 in
  `status` and in the digest.
