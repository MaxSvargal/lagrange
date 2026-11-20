## Why

On dev1 (verified 2026-11-17) the account's limit of run units is
`turns` 12, one setting in the account's loop database, set by the
`loop_host` role
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/turns.yml`,
`mix lagrange.loop limits --turns N`). Each watch's room is that limit
less every `lagrange-loop-<8hex>` unit of the account, of any product
(`coding-loop/FR-321`; `room/1` at
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:431`, the wait reason
at `packages/lagrange_loop/lib/lagrange/loop/watch.ex:366`). The Lagrange
watch filled all 12 units, so RESHER had 0 change loops and 9 approved
changes waiting "the machine's limit of 12 loops at once". Nothing gives
a product a floor: `loop: [lanes:]` and the profile's `lanes` and
`slots` bound coder turns and the warm pool, not run units, and the
capacity ledger of `share-one-capacity-ledger-across-a-hosts-loops`
(`coding-loop/FR-191` to `FR-194`) shares model capacity across
accounts, not the run units of one account.

## What Changes

- **A product declares a reserve of run units**
  (`coding-loop/FR-532`). `loop: [reserve_runs: N]`, a non-negative
  integer, default 0; the host profile may set it per checkout with
  `reserve_runs: %{"<checkout>" => N}`, over the `loop:` value. Each
  watch tick writes its product's demand row in the account's loop
  database: the reserve, its run units and its approved changes held only
  by the limit.
- **A watch's room leaves the waiting products' unused reserves free**
  (`coding-loop/FR-533`). Room is `turns` less every run unit of the
  account less, for each other product with a live demand row that has
  approved work waiting, the part of its reserve its own units do not
  use. A product with nothing waiting reserves nothing, so an unused
  reserve is lent. No run is stopped to free a reserve.
- **Status shows each product's reserve and use** (`coding-loop/FR-534`).
  `mix lagrange.loop status` and `limits` print one row per product of
  the account: reserve, units running, changes waiting on the limit and
  units held for it, by checkout name only.
- **The host role writes the reserve** (`deployment/FR-427`). A
  `lagrange_loop_repos` row may carry `reserve_runs`; the `loop_host`
  role writes it into the account's profile, refuses a converge whose
  reserves add up to more than the account's `turns`. dev1's host repo
  row of `resher` gets `reserve_runs: 3` (a person step: the package
  names no product).

## Non-Goals

- Preempting a running unit to free a reserve. A reserve is met as units
  end.
- Run units across accounts or hosts. The capacity ledger
  (`coding-loop/FR-191`) stays the one host-wide fact, for model
  capacity; this change does not add a second one.
- Coder turn lanes, the warm pool or provider lanes.
- A strict arbiter between two watches that decide in the same instant;
  the overshoot stays as bounded as under `coding-loop/FR-321` (design
  D4).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-532`, `coding-loop/FR-533` and
  `coding-loop/FR-534`.
- `deployment`: adds `deployment/FR-427`.

## Metric

- Minutes in which an account's product with approved work ready had 0
  run units while another product of the account held all of `turns`:
  on dev1 2026-11-17 RESHER sat at 0 of 12 with 9 waiting. Target: with
  a reserve R, no product with work waiting stays below
  `min(R, waiting)` units for longer than its siblings' longest run
  after it starts waiting; falsified by the dev1 scenario
  (`coding-loop/FR-533/S1`) or a status row showing it.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Config` (`reserve_runs`),
  `Lagrange.Loop.HostProfile` (the key `reserve_runs`, added to the
  closed key list of `coding-loop/FR-140`), a demand resource in
  `Lagrange.Loop.Store`, `Lagrange.Loop.Watch` (`room/1`, `in_flight/2`
  attributed by loop row), `Lagrange.Loop.Limits` and the `status` and
  `limits` commands.
- `lagrange_host`: `priv/ansible/roles/loop_host` (`host_profile.exs.j2`,
  `turns.yml`); dev1's host repo row of `resher`.

## Consumers

- RESHER's loop (`.gatehouse.exs`, `loop:`), which gets a floor of 3 run
  units on dev1.
  - Cost: one host repo value; no change to its `loop:` section.
  - Escape hatch: no `reserve_runs` keeps `coding-loop/FR-321` as it is.
- Lagrange's own loop on dev1, which lends up to 3 units while RESHER
  waits.
  - Cost: none; its reserve is 0 by default.
  - Escape hatch: as above.
