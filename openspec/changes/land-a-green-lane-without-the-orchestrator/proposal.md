## Why

Landing still waits on the orchestrator. On 2026-11-21 it gathered the
green lanes into a train by hand, ran the train's prepush, fast-forwarded
`main` on the dev mirror, ran `mix gatehouse.seat.install` on the loop
host and raised the Lagrange pin in the products. The owner asked for one
automatic chain from a green lane to `main`, with the time it takes
reported.

Most links of that chain are approved, and several are built on the
pending train `land/train-1121L`:

- The queue and its lander (`coding-loop/FR-155`,
  `Gatehouse.OpenSpec.Land`), the watch that starts the lander, the
  `train/` intake that queues a mirror branch and pushes its merge to the
  mirror's `main` and `green`, and `green` only on a prepush of the exact
  tree (`coding-loop/FR-598` to `FR-600`, `land-green-lanes-in-host-trains`,
  built and archived on `land/train-1121L`).
- A red entry leaves the queue as returned and the next lands
  (`coding-loop/FR-155/S4`, task 1.2 of `land-every-lane-through-one-queue`;
  its blocker `Gatehouse.LaneReport` is now on the base); batches bisect to
  the culprit (`coding-loop/FR-456`, `prove-landings-in-measured-batches`).
- The pin raise after a green platform `main` (`platform/FR-317`,
  `coding-loop/FR-625`, `raise-a-consumers-pin-after-a-green-platform-main`,
  approved on `land/train-1121L`).

Four links are missing, read on the base at `37a4ef76f`:

1. **The lander proves on the loop host's own seat.** Its `prepush` step
   runs `mix prepush` in the lane under a local heavy seat
   (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:26-28`).
   On dev1 at load 40 that run refused "over ceiling 24", and nothing
   landed; the check host (32 cores, load 0) was cleared as CI on
   2026-11-21 and is already a seat the loop host names
   (`deployment/FR-455`, `Gatehouse.HeavyRun.Remote.seats/1`). A busy seat
   (`lagrange-lane-gate` exit 75) or a dropped ssh would today count as a
   red lane.
2. **Nothing runs the host's install steps after `main` moves.** The
   orchestrator ran `mix gatehouse.seat.install` by hand after each
   landing; no setting names such a step.
3. **The time from a queued lane to its landing is not reported.** The
   land log keeps the entry's `queued` time
   (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/store.ex`,
   `put/2`) and the outcome's `time`, but no outcome carries the lead time
   and `mix gatehouse.land status` prints none.
4. **A landing push trusts whatever `origin` is.** `Lagrange.Loop.Land`
   pushes `main` and `green` to `origin` whenever `push: true`
   (`packages/lagrange_loop/lib/lagrange/loop/land.ex:175-182`); the train's
   push does the same. Pushing beyond the dev mirror is the owner's act,
   kept today only by how the host's clones are made.

## Evidence

Measured by the orchestrator on 2026-12-06: for every lane, `mix
gatehouse.lane.push` through the loop host's mix shim ran on a seat whose
detached checkout "is not a lane branch; nothing pushed". The orchestrator
then bundled the lane, ran the land gate, compared `HEAD^{tree}` with the
gate's tree, checked the fast-forward and pushed by hand. The shim's
routing is the draft `push-a-lane-from-its-own-worktree`; the landing
after it is this change's.

## What Changes

- **The lander proves on a remote seat and waits out a busy one
  (`coding-loop/FR-682`).** With `.gatehouse.exs` `land: [proof: :remote]`
  the `prepush` step sends the lane's clean head to the repository's
  remote seats in order through `lagrange-lane-gate REPO prepush`
  (`deployment/FR-422`). A refused run goes to the next seat; when every
  seat refused, or a started run lost its connection, the lander tries
  again after `proof_retry_s` up to `proof_attempts` times, then logs the
  entry `waiting` and ends its run with the entry still queued. Only a
  gate that ran and failed is a red lane.
- **Each landing carries its lead time (`coding-loop/FR-683`).** A landed
  outcome records `queued` and `lead_s`, from the branch's first queue
  entry to its landing; `mix gatehouse.land status` prints the median and
  p90 over the last 20 landings.
- **The watch runs the after-landing commands (`coding-loop/FR-684`).**
  `loop: [after_landing: [ARGV, ...]]` lists commands the watch runs in
  the repository's checkout once per new base head, in order; a failing
  command opens one inbox item and stops nothing else. Lagrange's host
  lists `["mix", "gatehouse.seat.install"]`.
- **A landing pushes only to the mirror on its host
  (`coding-loop/FR-685`).** A loop landing with `push: true` pushes only
  when `origin`'s push URL is a path on this machine; any other URL fails
  the landing at step `push`, naming it, and pushes nothing.

## Non-Goals

- The intake, the lander's start and the mirror push of the train:
  `coding-loop/FR-598` to `FR-600` on `land/train-1121L`.
- Returning a red entry and landing the rest, batching and bisection:
  `coding-loop/FR-155/S4` and `coding-loop/FR-456`.
- The pin raise in each product that pins Lagrange: `platform/FR-317` and
  `coding-loop/FR-625`; the stable-tag bump `coding-loop/FR-653` stays.
- Pushing to GitHub or any remote but the dev mirror. The mirror's own
  forward (`deployment/FR-303`, `deployment/FR-443`) is unchanged.
- Choosing among remote seats by expected finish (`testing/FR-1347`); the
  lander takes them in their declared order.
- The check host's key on the loop host: `deployment/FR-455` makes it, and
  adding it to the check host's clients is a person's act.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-682` to `coding-loop/FR-685` (added).

## Metric

- `land_lead_minutes`, lower: median minutes from a branch's first queue
  entry to its landing, printed by `mix gatehouse.land status`. No
  baseline; task 5.2 records the first 20 landings as `MEASURED <date>`.
  Falsified if, after the chain runs a week, the median is not under 60.
- Trains the orchestrator built or pushed by hand: at least one a day on
  2026-11-21 (observed). Target 0.

## Impact

- `gatehouse`: `Gatehouse.Config` gains the `land:` key.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Land` (the `waiting` outcome,
  the lead time, `status`, `mix gatehouse.land run` exit 75),
  `Gatehouse.OpenSpec.Land.Steps` (the remote proof).
- `lagrange_loop`: `Lagrange.Loop.Watch` (the after-landing call),
  `Lagrange.Loop.AfterLanding` (new), `Lagrange.Loop.Config`
  (`after_landing:`), `Lagrange.Loop.Land` (the push guard, the `waiting`
  queue status).
- Lagrange's `.gatehouse.exs` (a person step): `land: [proof: :remote]`
  and `loop: [after_landing: [["mix", "gatehouse.seat.install"]]]`.
