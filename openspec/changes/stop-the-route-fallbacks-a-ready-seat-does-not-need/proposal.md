## Why

A loop gate routed to the check host (`coding-loop/FR-723`, in
`route-each-loop-gate-to-the-seat-that-finishes-first`) falls back to the loop host for four
reasons that a ready seat never needed. Every fallback runs the whole
precommit on 130.17.17.61, the host that is already at load 60 to 70 on
16 cores, while 178 sits at about half idle.

- **A tree with no commit of its own cannot be bundled.**
  `Gatehouse.HeavyRun.Remote.pack/3` bundles the run's commit over
  the newest base the seat holds, and since c8037109b over the commit's
  parents when the base already reaches it
  (`packages/gatehouse/priv/mix/gate_slot.exs:1143-1157`); task 1.1 first
  shows a refusal from a client that has c8037109b, else drops `coding-loop/FR-770`
  (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:283-292`), and
  `Offload.bundle/2` runs `git bundle create ... --not BASE`
  (`packages/gatehouse/priv/mix/gate_slot.exs:1124-1136`). When the commit
  is already in the seat's mirror, git refuses an empty bundle and the run
  is refused with "the bundle failed (fatal: Refusing to create empty
  bundle.)". That happened in 9 of the 43 fallbacks on 2026-11-22.
- **The seat report runs in a stale clone.** `lagrange-lane-gate REPO heavy
  seat` answers from the first seat clone with whatever code that clone was
  last left at
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:97-113`).
  The `seat` subcommand only exists since `179fb351f` (2026-11-17), so an
  older clone answers `mix gatehouse.heavy: no executable named seat`. The
  route then drops 178 as "not answering" (8 route lines).
- **The seat's estimate is borrowed from the asking host.** The loop gate
  asks for the kind `mix precommit`
  (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:33`), the lane gate
  records its precommit runs as `step:precommit`
  (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:175-189`), and a seat
  with no row of the asked kind takes the local figure
  (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:105-113`). In 70 of
  130 route lines where 178 answered, its estimate equals the local one to
  the second. Both seats then tie, and "a tie goes to local" whenever the
  loop host is under its ceiling.
- **The loop host asks itself over SSH.** `./.gatehouse.exs:234` names
  `dev1@130.17.17.61` as the hand-back seat, and the loop runs as `dev1` on
  that host. 183 route lines show `dev1@130.17.17.61 not answering
  (answered exit 255: Permission denied (publickey))`. It costs one SSH
  handshake per report and one more column of noise per route line.

The measurements are under design.md, `## Evidence`.

## What Changes

- **`coding-loop/FR-770`:** a routed run whose commit the seat's mirror
  already holds is sent with no bundle; the seat checks that commit out.
- **`coding-loop/FR-771`** (overlaps approved `deployment/FR-457`, a new
  lane-gate seat answers before its first run; it extends that rule, not a second one):
  the lane gate answers `heavy seat` from code no
  older than the remote's `main`, not from whatever tree its first clone
  ran last.
- **`coding-loop/FR-772`:** a seat answers the estimate of `mix precommit`
  from its own lane-gate precommit runs; a borrowed estimate is named as
  borrowed on the route line and never wins a tie. This modifies approved
  `testing/FR-1438` (borrow the local figure) and `testing/FR-1445` (a tie
  goes to local), and sends more runs to the check host: a person decides it
  by approving this change.
- **`coding-loop/FR-773`:** a seat whose host and user are the asking
  process's own is not asked over SSH; it is the local seat.

## Non-Goals

- Moving the compile off the loop host before the route
  (`coding-loop/FR-764` in `automate-the-orchestrators-routine-found-on-1123`).
- The floor of idle cores on 178 and the fallback against a busier loop host
  (`compare-both-seats-load-per-core-before-a-refused-gate-falls-back`,
  `count-a-hosts-effective-cores-in-its-load-rules`).
- One admission seat for every gate run (`admit-every-gate-run-through-one-seat`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-770` to `coding-loop/FR-773` (added).

## Impact

`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`,
`packages/gatehouse/lib/gatehouse/heavy_run/route.ex`,
`packages/gatehouse/priv/mix/gate_slot.exs` (`Offload.bundle/2`),
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.
No data or interface changes; the route line gains one word.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Routed runs refused for an empty bundle | 9 on 2026-11-22 (MEASURED 2026-11-23) | 0 |
| Route lines with a seat "not answering" from an old clone | 8 (MEASURED 2026-11-23) | 0 |
| Route lines where the remote estimate is the local one | 70 of 130 (MEASURED 2026-11-23) | 0 unnamed |
| Route lines asking the loop host over SSH | 183 (MEASURED 2026-11-23) | 0 |
