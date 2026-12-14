## Why

The owner, 2026-12-10 (translated): "The prepush is very long, we must think how to speed it up several times. It goes
as a Lagrange draft change with measurements. Finish this, especially what already exists."

A healthy RESHER prepush takes about 3000-3700 s, Lagrange's `boundary.packages` step alone up to 1984 s, and since
2026-12-06 every prepush started on 130 stalled about 8000 s on a refused key in
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:428` (see `## Evidence`). Most of the levers that cut this are already approved changes
with open tasks. This change orders them by measured savings, so they land in that order, and specifies only the four
gaps no approved change covers. It names one metric and the measurement that closes it.

## Evidence

Orchestrator readings of 2026-12-10, from the verdict stream on 178 (`/var/lib/lagrange/verdicts/stream.jsonl`) and the
prepush logs on 130 (`~/loops/logs/prepush-*.log`):

- **A refused key stalls every prepush on 130 about 8000 s.** `lagrange-mix` on 130 uses
  `LAGRANGE_MIX_KEY=/etc/lagrange/fleet.key` (`/etc/lagrange/mix.env`, written by the `loop_host` role,
  `deployment/FR-1676`). 178's gate `authorized_keys` lacked that key, so each call printed "gate@178.172.172.255:
  Permission denied (publickey)", which the shim counts as busy (`coding-loop/FR-1919`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:428`), then "all 4 fallback slots of this host
  are taken" and a wait of `LAGRANGE_MIX_MAX_WAIT_S` (7200 s, `lagrange-mix:76`). The fleet derivation gives no
  authorized line to a check-only host whose mix routes to a check host: `seats_of/2` is empty for any row not of role
  `:loop`, so `clients/2` never names it (`packages/lagrange_host/lib/lagrange_host/fleet.ex:292`, `:315`). Red
  `green-full` rows: RESHER `0c2949aa` 7993 s, `5dbee61b` 8832 s, `00d4f81c` 8483 s, `127f4724` 8221 s; Lagrange
  `3f66f59c` 11929 s, `3cfb1a3b` 10642 s, `4d5d27d3` 8068 s, `42146d05` 7998 s, `861443bb` 8025 s, `e965e518` 83083 s.
  Prepush `ffd5fccc` ran 12 h hung (5 affected lanes "running", 14 idle cores) and was cancelled 2026-12-10 08:20Z.
  Stopgap of 2026-12-10: a `check-host-178` row of `lagrange_loop_gate_clients` (`deployment/FR-454`).
- **Re-checked 2026-12-10 by this lane.** `prepush-0c2949aa.log` and `prepush-1ad871ee.log` on 130 end in the repeated
  publickey line and "lagrange-mix: waited 7200 s for a seat of resher; stopped"; in `1ad871ee` that stop is the
  missing-input red of `mix assets.build`. The tail of 3000 rows of the 178 stream holds 34 `green-full` verdicts since
  2026-12-04, 2 of them green (RESHER `cc2e8cdc` 4541 s, `1ad871ee` 5361 s, `started_at` to `ended_at`); its row for
  `0c2949aa` spans 6547 s, the 7993 s above counting from the start on 130.
- **A healthy RESHER prepush is about 3000-3700 s:** the `test-N` partitions 650-1164 s, `browser` about 773 s,
  `committed` about 680 s, a start overhead of 60-80 s per lane, and stalls while lanes wait for cores.
- **A Lagrange prepush:** `boundary.packages` 773-1984 s; `affected` is mostly queue wait; `starter`, `gettext`,
  `source_rules`; `openspec.check` 254-307 s against its 30 s budget (`gates/FR-028`); `ansible_lint`.

## Metric

`prepush_wall_seconds_p90`, with `p50` beside it, per repository: the seconds from `started_at` to `ended_at` of the
`prepush` and `green-full` verdict rows of the verdict stream on the check host, over the 7 days before the reading.
The target is at most a third of the healthy figure of 2026-12-10: RESHER p90 at most 1200 s (a third of 3700 s), and
Lagrange p90 at most a third of the healthy p90 task 5.1 records. Task 5.1 records the base, task 5.2 each reading after a group of levers lands, as
`MEASURED` rows in `docs/agents/measurements.md`.

## The levers, in order of measured savings

Each row is an approved change, or a draft, that this change relies on and does not re-specify; its open tasks land in
this order. Savings are per RESHER prepush unless named.

| # | Change | Open tasks | Saves (estimate from the Evidence) |
|---|---|---|---|
| 1 | this change, `coding-loop/FR-2253`, `deployment/FR-2307` | 1.1-2.2 | 4300-8900 s per stalled run, and the 83083 s outlier, back to the healthy figure |
| 1 | `alert-a-check-host-that-refuses-the-loop` | 1.1, 1.2, 2.1, 2.2 | the hours before a person sees a refused key |
| 1 | `declare-the-ci-seats-from-the-fleet` | 1.1, 2.1 | a seat outside the fleet is refused before a run is sent |
| 2 | `stop-a-quiet-test-lane-on-an-idle-seat-and-dump-its-stacks` | 1.1, 2.1 | a hung run (12 h, `ffd5fccc`) ends in minutes |
| 3 | `rerun-a-tree-only-where-its-passes-are`, `share-step-results-across-a-hosts-gate-trees`, `record-one-verdict-per-tree`, `publish-a-prepush-verdict-by-tree`, `schedule-gate-work-by-measured-cost` (1.1-2.4) | 1.1-4.2; 1.1-5.1; 1.1-5.2; 2.1; 1.1-2.4 | a whole run (3000-3700 s) for each tree already proved; a rerun only the failed files |
| 4 | done in RESHER 2026-12-10: `browser` lane nightly only (see Consumers) | none | about 773 lane seconds per prepush |
| 4 | this change, `testing/FR-2082` (RESHER `committed`) | 3.1, 3.2 | about 680 lane seconds; part of it as wall where lanes wait for cores |
| 5 | `run-prepush-steps-per-changed-package`, `spend-the-prepush-on-what-changed`, `key-each-openspec-check-on-the-paths-it-reads` | 0.1-2.3; 5.1, 6.1; 1.1-3.1 | Lagrange: `boundary.packages` 773-1984 s to at most 30% (`gates/FR-074`), `openspec.check` 254-307 s to about 30 s |
| 6 | `partition-a-full-suite-by-its-seats-cores`, `spend-a-gates-wall-time-on-its-idle-cores`, `size-the-test-partitions-from-recorded-peaks` | 4.1; 7.1; 1.1-4.1 | the longest `test-N` partition (1164 s) toward the mean (about 650 s) |
| 7 | this change, `deployment/FR-2308`; `cancel-prepush-runs-on-a-passed-base`; draft `give-a-landing-gate-its-own-idle-floor` | 4.1; 1.1-3.1; 1.1, 2.1 | the queue wait of a landing behind lane runs and stale runs |
| 8 | `seed-each-lane-gate-seat-from-a-warm-build-of-main`, `seed-each-train-checkout-from-a-warm-build-of-mains-lock` | 1.1, 2.1; 2.1-4.1 | 60-80 s of start overhead per lane |
| 9 | `stop-a-prepush-at-its-first-cheap-red`, `run-a-gates-cheap-tier-first`, `bound-the-prepush-plan-and-stop-it-at-the-first-red`, `fail-a-gate-in-seconds-on-a-missing-input`, drafts `keep-a-prepush-going-and-stream-each-red` and `run-a-light-gate-locally-when-the-check-host-is-busy` | 3.1; 2.2, 4.1; 1.1, 7.1, 8.1; 5.6; 1.1-4.1; 1.1-2.2 | the time to a red's first line, not a green run's wall |
| 10 | `run-a-prepush-step-in-the-lane-gate-on-its-touch-set` | 1.1-3.2 | reds found in the lane gate before a prepush starts |

## What Changes

- **`coding-loop/FR-2253`: a refused key fails the route in seconds.** `lagrange-mix` reads an ssh 255 with
  "Permission denied (publickey" or "Host key verification failed" as a refusal, not a busy host: the host leaves the
  run, a light gate runs in the warm checkout here at once (`deployment/FR-2022`), a run with no host left and no room
  here exits 69 before its first poll, and the first `build:refused:HOST` row raises the alert of
  `coding-loop/FR-2169` for the person channel.
- **`deployment/FR-2307`: the fleet authorizes every host whose gates route to a check host.** A row of any role whose
  `checks:` names a check host is its client: the check host authorizes its `fleet_key` with `restrict` and the row gets
  the `check_hosts` its `lagrange-mix` and prepush route read. A routing row without a recorded key is refused.
- **`deployment/FR-2308`: a check host keeps a heavy seat free for a landing.** The heavy queue admits a lane run only
  while `GATEHOUSE_HEAVY_LAND_SEATS` heavy seats (default 1, from `lagrange_loop_lane_gate_land_seats`) stay free; a
  `main` or `land` run takes any free seat. Lane-gate seats already keep `LANE_GATE_LAND_SEATS`; heavy seats did not.
- **`testing/FR-2082`: a product's slow lane runs in a prepush only on touch.** A lane of a lane table may declare
  `deferred: [touch: [glob]]`; a run with a base starts it only when the diff touches a glob or the closure of its
  tests, and a run without a base, the nightly proof among them (`deployment/FR-423`), runs it always. The nightly red
  of a deferred lane is a base finding for later branches (`testing/FR-1496`).

## Non-Goals

- No re-specification of the changes in the table above; their tasks stay theirs.
- No change to the busy waits of a check host that answers 75 or times out, nor to the alert of the collector's probes.
- No deferral of a lane by Lagrange itself: a product declares it in its own lane table.
- No hand stopgap is removed by this change; the `check-host-178` row of 2026-12-10 goes once `deployment/FR-2307`
  derives the same line on its next converge.

## Impact

- `packages/lagrange_host`: `lagrange-mix`, `lib/lagrange_host/fleet.ex`, the `loop_host` role's heavy-queue env and
  the tests `test/loop_host_mix_test.exs` and `test/host_fleet_derive_test.exs`.
- `packages/lagrange_loop`: `Lagrange.Loop.HealthPass` reads `build:refused:` rows; `test/lagrange/loop/health_pass_test.exs`.
- `packages/gatehouse`: `Gatehouse.HeavyRun.Queue` (kept seats), `Gatehouse.Tests.Lanes` (deferred lanes), the tests
  `test/gatehouse/heavy_queue_land_seats_test.exs` and `test/gatehouse/tests/lanes_deferred_test.exs`.
- Reaches 130 and 178 through their next converge after landing.

## Consumers

- Every host repository with a fleet, through `packages/lagrange_host/lib/lagrange_host/fleet.ex`: a check-only host
  that routes its mix to a check host names it in `checks:`; the next converge writes the authorized line that the hand
  row of `deployment/FR-454` writes today.
  - Cost: one `checks:` key per such row.
  - Escape hatch: keep the hand `lagrange_loop_gate_clients` row.
- RESHER, done 2026-12-10 by the owner's order (train `land/tails-1210`): the `browser` lane left
  `ResherGates.TestLanes.base_lanes` (`tools/gates/test_lanes.ex`), and `mix test.tiers`, which is
  `gatehouse.lanes --set browser`, runs it at night through `deployment/FR-423` (`lagrange-prepush --nightly`). Saving:
  about 773 s of lane time per prepush. It needs nothing of this change.
- RESHER, proposed: its `committed` lane (about 680 s) is still in each prepush. RESHER's own change declares
  `deferred: [touch: ...]` on it, with the globs of its committed-connection code, after its pin reaches this one; its
  nightly keeps running it.
  - Cost: one entry, and a committed red can reach main and be found by the next nightly; the affected-only landing
    rule fixes it forward.
  - Escape hatch: `GATEHOUSE_DEFERRED=run`, or no `deferred:` entry, runs every lane as today.
- Every product prepushing through `mix gatehouse.heavy` on a check host: a lane run may wait while one heavy seat is
  kept for landings.
  - Escape hatch: `lagrange_loop_lane_gate_land_seats: 0`.
