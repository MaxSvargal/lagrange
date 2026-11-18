## Context

See proposal.md, Why. Every checkout of one account reads one host profile
and one loop database (`lagrange_loop_<account>`, `host_profile.exs.j2`),
so the setting `turns`, the `loops` rows (with `repo_root`) and the run
units of the user manager are already shared by the account's watches.
`Watch.in_flight/2` counts the account's `lagrange-loop-<8hex>` units and
`room/1` subtracts them from the limit; nothing tells one watch whether
another product is waiting.

## Goals / Non-Goals

**Goals:** a product with approved work gets up to its reserve of run units
as units end; a reserve nobody waits on costs nothing.

**Non-Goals:** see the proposal.

## Decisions

- **D1. Demand lives in the loop database, beside `turns`.** One row per
  checkout root in a new `Lagrange.Loop.Store` resource (`run_demands`:
  `repo_root`, `reserve`, `running`, `waiting`, `interval`, `ticked_at`),
  upserted by each tick. The limit and the units are per account, and so
  is this database. *Alternative:* the capacity ledger of
  `share-one-capacity-ledger-across-a-hosts-loops`. Rejected: the ledger is
  host-wide and counts provider lanes of coder turns; run units are an
  account's memory and cores. The change reuses the ledger's liveness rule
  for a want (`coding-loop/FR-192`) instead of inventing one.
- **D2. Units are attributed by loop row.** A unit's 8-hex suffix is the
  prefix of a `loops` row id, whose `repo_root` names the product. No unit
  property is added. A unit with no row (a row lost with a remade database)
  counts against the limit, as today, and to nobody.
- **D3. Held = waiting others' unused reserve.** For watch P:
  `room = turns - units - sum over live rows q != P with waiting > 0 of
  max(reserve_q - running_q, 0)`. `waiting` is the count of approved
  changes this tick held only by the limit, so a product busy within its
  reserve, or idle, lends the rest. P never subtracts its own reserve,
  which keeps one product alone on a host at today's room.
- **D4. No arbiter.** Two watches deciding in the same instant may both see
  the same free units, as under `coding-loop/FR-321` today; the overshoot
  is at most the starts of one tick and ends as units end. An advisory lock
  around count-and-start would serialise every watch's tick on
  `systemd-run`; not worth it at 2 to 3 products per account.
- **D5. Profile per checkout.** The profile is per account, so its
  `reserve_runs` is a map keyed by checkout directory name, the name
  `status` and the warm pool already use. A checkout the map omits keeps
  its `loop:` value. The key joins the closed key list of
  `coding-loop/FR-140`, as `slots` did in `coding-loop/FR-447`.
- **D6. The role checks the sum, the loop warns.** The role knows the
  account's `turns` it writes (`turns.yml`) and refuses reserves over it;
  the loop only warns in `status`, since a hand-set `turns` may drop
  below the reserves and the watch must still run.

## Risks

- A product that keeps changes waiting forever holds its unused reserve
  forever. Accepted: that is the floor asked for; `status` shows it.
