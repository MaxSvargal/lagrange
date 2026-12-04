## Why

The nightly whole proof (`deployment/FR-295`) runs on every account with a
prepush row: `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:137-139` includes
`green_full.yml`, which writes and enables `lagrange-green-full.timer`
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/green_full.yml`,
schedule `lagrange_loop_green_full_schedule`, `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:117`).
So dev1 on the loop host (130, 16 cores at load 25) proves main whole
each night, and so does the check host (178, 32 cores, mostly idle).

The check host's proof cannot move the loop host's green. `lagrange-green`
moves `refs/heads/green` of its own mirror by `update-ref`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:80`).
On 178 that mirror is the copy the 130 mirror forwards to. The 130
post-receive hook forwards to each check host with hold 0
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:13`)
and pushes `+refs/heads/*:refs/heads/*` (`post-receive.j2:53`), so the
next push to 130 force-forwards 130's older green over the one 178
moved. On 2026-11-26 the 178 proof moved green only in its own copy, and
the forward set it back (design.md, `## Evidence`).

The approved `forward-main-to-the-public-repository-by-fast-forward-only`
(`deployment/FR-1935`) takes `main` and `green` out of that forced
refspec, so the forward no longer sets a check-host copy's green back, and
a copy whose green is ahead of the mirror's refuses the older one. It does
not move the mirror's green to the commit 178 proved, and it does not stop
the 130 timer. Those two stay here.

## What Changes

- **`deployment/FR-1526`:** the nightly whole proof runs only on a host that
  is a check host of the repository. Everywhere else the role removes
  `lagrange-green-full.timer` and its service and disables them, so the
  130 dev1 timer goes off.
- **`deployment/FR-1527`:** on the check host, `lagrange-green` fetches
  `main` and `green` from the loop host's mirror right before the proof,
  proves that `main`, and on a pass moves green on that mirror by a
  push leased on the green it fetched. The mirror's post-receive then
  forwards the new green to every copy.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1526` and `deployment/FR-1527` narrow where
  `deployment/FR-295` runs and where its green moves.

## Non-Goals

- Changing what the proof runs or its tiers.
- One verdict store across hosts: the approved
  `publish-gate-verdicts-on-the-mirror` (`gates/FR-092`, `gates/FR-093`).
- The refspec of the forward, for `main` and `green` and for every other
  head: the approved `forward-main-to-the-public-repository-by-fast-forward-only`
  (`deployment/FR-1935`) and `forward-each-mirror-as-declared`.

## Impact

- `packages/lagrange_host`: role `loop_host` (tasks named in tasks.md),
  `lagrange-green`, the `lagrange-green-full` unit templates.
