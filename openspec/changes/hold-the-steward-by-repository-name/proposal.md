## Why

The steward now runs from its own checkout, `/var/lib/lagrange/steward/lagrange`
(`steward-the-loop-host-by-a-written-policy`, task 1.4). That exposed three
gaps in the same change, and a flake beside them. The steward timer stays off
until the first item below lands.

- **The kill switch misses the steward.** `Pause.held/1` reads holds whose
  `repo_root` equals the steward's own checkout path
  (`packages/lagrange_loop/lib/lagrange/loop/steward/pause.ex:48`), and
  `mix lagrange.loop pause --steward` writes the path of the directory it
  runs in (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:731`, `File.cwd!()`).
  Run from the owner's checkout, it writes the owner's path, and the
  steward, reading its own, never sees the hold. The digest has the same
  key: `Digest` lists and reads its item through `Inbox.items(root)`
  (`packages/lagrange_loop/lib/lagrange/loop/steward/digest.ex:45`), so an
  escalation the steward writes in its checkout is invisible to
  `mix lagrange.loop inbox` run from the owner's. MEASURED 2026-11-16: the
  two paths differ, and the code reads `repo_root == ^root` in both places.
  The repository already has a name that does not depend on the path:
  `steward.ex:110` and `lagrange.loop.ex:340` take `Path.basename(root)`
  where they need one.
- **The unit has no `ExecCondition`.** Design D6 says the unit reads the
  pause hold before it starts, so a paused steward does not start at all;
  `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.service.j2:11`
  has an `ExecStart` and no `ExecCondition`. MEASURED 2026-11-16: the
  template holds no `ExecCondition` line. Each timer tick of a paused
  steward starts a unit that compiles, connects and exits.
- **FR-366 promises a key the design forbids.** Filed as `SCR-001` of the
  steward change (`scr/001-the-steward-has-no-key-of-its-own.md`): the
  requirement says "its own key", the role sets `generate_ssh_key: false`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml:23`)
  and D3 says no key to any production host. FR-366 sits in an approved
  contract, so this is an SCR and not a requirement of this change.
- **A slot-node test waits a fixed time for a node that boots under load.**
  `LagrangeHost.SlotRpcTest` "the cutover's health check answers beside a
  slot whose environment pins the node's port" failed on 2026-11-16 with
  "the slot node never started" (seed 658589, under load) and passed alone.
  The wait is a fixed 30 s `assert_receive`
  (`packages/lagrange_host/test/slot_rpc_test.exs:203`). MEASURED
  2026-11-16 (a failure in a loaded run, a pass alone, as reported by the
  orchestrator). No open change covers it: `name-the-load-flakes-and-fix-them-at-their-causes`
  lists eight load flakes (H1 to H8) and none is this test;
  `keep-one-flake-ledger-and-owned-quarantines` records flakes and does not
  fix a test; `keep-the-slot-node-flags-out-of-rpc` wrote the test and
  `deploy-every-product-with-the-framework-scripts` (task evidence) and
  `lagrange-hosting-owns-its-gateway` (task evidence) already saw the same
  failure as "a peer-node start timeout" and only reran it.

## What Changes

- **Holds and the digest are keyed by repository name**
  (`coding-loop/FR-516`). The `steward` hold carries the repository's name,
  so a pause written from any checkout of the repository stops a pass run
  from any other. The steward digest item is keyed by the same name.
- **The unit checks the hold before it starts** (`coding-loop/FR-517`):
  `lagrange-steward.service` gets an `ExecCondition` that runs a check
  command, which exits 1 while the steward is paused and 255 when it cannot
  tell.
- **A task for the slot-node flake**: the test waits for the node to be
  ready, not for a fixed time (task 3.1).
- **An SCR for FR-366** in the steward change, not a requirement here.

## Non-Goals

- Other holds (`pause`, `pause --staging`, `--unprioritized`). They share
  the path key; whether to move them too is the open question in design.
- Starting the steward timer. It stays off until task 1.1 lands.
- A slot-node start-up speedup. Only the wait changes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-516` and `coding-loop/FR-517` (added).

## Metric

- Steward hold seen from another checkout: 0 of 1 on 2026-11-16 (the paths
  differ, MEASURED 2026-11-16); target 1 of 1 (`coding-loop/FR-516/S1`).
- Units started while paused: not countable before the timer is on; target
  0 (`coding-loop/FR-517/S2`).
- `SlotRpcTest` failures per 20 runs beside 2 loaded runs: 1 failure seen
  on 2026-11-16; target 0 of 20, measured with `mix gatehouse.flake`
  (`testing/FR-1047`) in task 3.1.

## Impact

- lagrange_loop: `Lagrange.Loop.Store.Hold` gains `repo`, with a
  migration and a backfill; `Lagrange.Loop.Steward.Pause`,
  `Lagrange.Loop.Steward.Digest` and the `pause`, `resume` and `steward`
  commands of `mix lagrange.loop`.
- lagrange_host: `lagrange-steward.service.j2` and its test in
  `packages/lagrange_host/test/loop_host_steward_test.exs`;
  `packages/lagrange_host/test/slot_rpc_test.exs`.
- The steward change: one SCR file under its `scr/`.
