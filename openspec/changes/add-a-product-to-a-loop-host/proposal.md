## Why

Putting a product on a loop host takes a hand-edited inventory, a converge, a probe whose failures name no fix, and a first run that spends most of its time preparing a worktree. `mix host.converge` (`packages/lagrange_host/lib/mix/tasks/host.converge.ex:36`) installs what `lagrange_loop_repos` (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:8`) lists, and nothing adds a product to that list (MEASURED on 217.194.148.240, 2026-11-20, Lagrange, Axonn and Reelsberry).

## Evidence

- 2026-11-20, host 217: each product was added by editing `host_vars` in the host repository, then a converge, then `mix lagrange.loop setup` in the clone, by hand, three times.
- `mix host.probe --loop` reported `loop:phx_new` as `fail` while `phx_new-1.8.16` was installed and the probe's own check passed when run over ssh; the row named no fix, and the other `fail` rows of the same run named none either (`packages/lagrange_host/lib/lagrange_host/loop_probe.ex:136`).
- The first run in each product spent about 8 minutes in `Worktree.prepare` (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:158`), fetching deps and compiling, before the agent saw its first task; `mix lagrange.loop setup` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1487`) creates the database and the service unit only.
- MEASURED 2026-11-24, 130.17.17.61 (draft `pool-claude-accounts-and-place-runs-across-the-fleet`, `## Evidence`): the check host 178.172.172.255 receives the `lagrange`, `resher` and `ash_sdui` mirrors by forward (`openspec/changes/archive/2026-12-29-describe-the-host-fleet-in-one-file/proposal.md:9-14`) but is a `:check` row (`packages/lagrange_host/lib/lagrange_host/fleet.ex:11`), which gets seats and mirrors only, no loop account, slot or sign-in; the owner may give it harnesses of its own later, which this change's steps would then serve as for any loop host. One warm Lagrange build is 428 MB in 19,329 files under `_build` plus 116 MB in 10,807 files under `deps`, the size each host's warm slot adds per product.

## What Changes

- `mix host.add_product <repo>` adds the product to the host's inventory from its mirror URL, converges, runs the clone's `mix lagrange.loop setup` as the loop account, and ends on the probe rows for that product (`deployment/FR-450`).
- Every probe `fail` row names the command or converge variable that fixes it; `mix host.probe --fix` runs the fixes that are a converge (`deployment/FR-451`).
- `mix lagrange.loop setup` prepares one worktree slot per product, deps fetched and compiled, so the first run starts on its first task (`deployment/FR-452`).

## Non-Goals

- Signing in the agent CLI for the loop account; that stays `claude /login` per account (`hold-a-loop-through-a-sign-in-loss`).
- Starting runs and the status table from the workstation; `connect-the-orchestrator-to-its-loop-hosts` (`coding-loop/FR-407`, `coding-loop/FR-409`) covers them.

## Impact

`packages/lagrange_host` (new task, probe rows, inventory writer), `packages/lagrange_loop` (`setup` warms a slot).

## Consumers

- Axonn, joining a fresh loop host: one `mix host.add_product axonn` run instead of the inventory edit, converge and setup (`packages/lagrange_host/lib/mix/tasks/host.converge.ex`).
  Cost: setup takes the slot's compile time once, about 8 minutes on host 217.
  Escape hatch: edit the inventory and converge, as now.
- Reelsberry, on the same host: the same run; its first run starts on task 1.1 (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex`).
  Cost: one more slot's disk, the size of `_build` and `deps`.
  Escape hatch: `mix lagrange.loop gc` removes the slot.
