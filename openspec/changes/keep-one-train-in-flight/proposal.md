## Why

The owner, 2026-11-24 (said in Russian, in English here): "Automate it. In
the plan, the current train runs its check: one. Everything else
accumulates into the next one. Only in exceptional cases may the system
line up more (the orchestrator by hand), but the system optimizes."

Nothing in the platform keeps that rule today:

- The lander proves and lands one queued entry at a time. `drain/3`
  takes the queue's head (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:150`)
  and `land/4` runs that entry's own gate before its merge
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:230`,
  the `Steps.gate` call at
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:239`). Ten
  green lanes cost ten proofs.
- The approved batch proof (`coding-loop/FR-454` to `FR-459`,
  `prove-landings-in-measured-batches`) merges up to K entries into one
  proof, but says nothing about how many proofs may run at once, nor
  when a batch forms; K of `coding-loop/FR-457` caps a batch at 8.
- The lander lock of `coding-loop/FR-155`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:120`)
  keeps one lander process, not one train: a train built by hand with
  `mix lagrange.land --batch` or a host prepush of a `land/` branch runs
  beside it unseen.
- The watch never starts the lander (`Lagrange.Loop.Watch.tick/2`,
  `packages/lagrange_loop/lib/lagrange/loop/watch.ex:74`, calls only
  `Lagrange.Loop.Land.follow/3` at
  `packages/lagrange_loop/lib/lagrange/loop/watch.ex:83`);
  `coding-loop/FR-598` and the `train/` intake of `coding-loop/FR-599`
  (`land-green-lanes-in-host-trains`) add the start and the intake, and
  `coding-loop/FR-650` (`land-a-host-proven-train-in-one-command`) a
  cadence, but none bounds the trains in flight.
- `coding-loop/FR-556` to `FR-559` (`keep-coding-while-the-train-proves`)
  let loops keep coding while a train proves; they assume the queue
  gathers the next train, which no requirement says.

On 2026-11-24 the orchestrator ran trains 12b, 13 and 14 as separate
prepush runs on the gate host: 7 prepush runs of 7.6 to 97.9 minutes,
381 minutes in all, 5 of them red, for 18 landed lanes; it planned
trains 15 to 19 the same way until the owner asked to fold them into
one (design.md, Evidence). The stopgap now doing the owner's rule is a
shell daemon in the orchestrator's home, `~/orch/trainq.sh`: it queues
green lanes, keeps one train in flight, counts a hand-run train, forms
the next train after a settle window of 300 s or a maximum wait of
1200 s, holds conflicting and red entries, requeues on a refusal or a
moved base, and runs the train's approvals and rehearsals once. This
change makes the platform do the same, so the script retires.

Amended 2026-11-25: one train per repository, RESHER's included. The
stopgap has served two repositories since 2026-11-24, and its first
RESHER trains showed what a Lagrange-only rule lacks (design.md,
Evidence):

- RESHER has no `land:` section (`resher@2db917e6:.gatehouse.exs:29` is its
  `loop:` block, with `finish_gate: "prepush"`, and no train key beside it),
  so nothing forms or bounds its trains.
- Its approvals are person commits of its own command,
  `mix resher.approve C --commit`
  (`resher@2db917e6:tools/mix/tasks/resher.approve.ex:1`, the trailers at
  `resher@2db917e6:tools/gates/approve.ex:515`), not Lagrange's.
- A Lagrange rehearsal held the forming step for 7 minutes, and a RESHER
  entry waited for it.
- A train child kept the former's lock, so a restarted former could not
  start while a train flew.
- A train whose push of main was refused was logged as landed, and the
  merged `train/` and `land/` refs of landed trains stayed on the remote.

Amended again 2026-11-25: the train computes its rehearsal set. The
stopgap rehearsed only what a person wrote in an entry, while the prepush
step `loop.rehearsal` judges what the merged diff and its `Change:`
trailers name (`lagrange@c5bd47342e:ops/lib/loop_rehearsal.ex:244`), and no entry holds that:
one lane's edit of `runner.ex` makes the step judge the other lanes'
changes too. Train 24 went red on it with 14 of 28 named changes not
rehearsed, and train 23's branches would have (design.md, Evidence).
`coding-loop/FR-266` covers only `mix lagrange.land`, which rehearses
inside its own landing (`ops/lib/land_batch.ex:319`), not a train of the
queue.

## What Changes

- **One train in flight per repository (`coding-loop/FR-848`).** Queue,
  flight record and log rows are keyed by the repository, and two
  repositories on one host fly a train each. A
  flight record beside the land queue names the train in its prepush;
  the lander, `mix lagrange.land --batch` and `--train`, and an express
  take it; a host prepush of a train branch the record does not name
  counts as a hand train in flight.
- **Everything else rides the next train (`coding-loop/FR-849`).** A lane
  that turns green while a train flies joins the land queue. When the
  flight ends, the next train forms from at most `land: [max_lanes:]`
  (default 3) queued entries, approvals first, then the oldest (SCR-002), once the newest entry has settled for `land: [settle_s:]` or the
  oldest has waited `land: [max_wait_s:]`, both in `./.gatehouse.exs`.
- **Held, requeued, never lost (`coding-loop/FR-850`).** An entry that
  does not merge onto the train is held with its conflicting paths; a red
  train is split in halves until its culprit is held, and a head red alone
  twice joins no train (SCR-001, SCR-002); a red of the host or the base
  reruns once;
  a refusal at the gate's door or a moved base puts the entries back in
  the queue at their places. An entry is landed only once the push of main
  exited 0; a refused push holds the train.
- **The express train, by exception (`coding-loop/FR-851`).** `mix
  gatehouse.land express` starts a second train in parallel only with a
  `--reason`; the land log, `status` and the metric show it.
- **Approvals and rehearsals once per train (`coding-loop/FR-852`).** The
  train commits the approvals its entries name, deduplicated, through the
  product's approve command of `land: [approve:]`, and runs one
  rehearsal of the set of `coding-loop/FR-870`, both on the merged
  train branch before its prepush. The rehearsal runs outside the forming
  step, whose next pass collects its exit.
- **The train computes its rehearsal set (`coding-loop/FR-870`).** Through
  the product's command of `land: [rehearsal_set:]`, run on the merged
  train after its approvals: for Lagrange the changes `loop.rehearsal`
  rejects there, with the entries' `--rehearse` changes. A set that cannot
  be computed holds the train, with no prepush.
- **A metric (`coding-loop/FR-853`).** `prepush_runs_per_landed_lane`,
  lower is better, in `mix gatehouse.land status` and in the flow group
  of the delivery vitals (`print-the-delivery-vitals-and-alert-on-thresholds`).
- **Merged train refs go (`coding-loop/FR-862`).** A landed train's own
  refs leave the remote when main contains them, and its clean worktree
  goes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: ADDED `coding-loop/FR-848` to `coding-loop/FR-853`,
  `coding-loop/FR-862` and `coding-loop/FR-870`.

## Non-Goals

- The batch size and the cheap tier (`coding-loop/FR-455`, `FR-457`),
  which stay with `prove-landings-in-measured-batches`; the split of a red
  train moves here (SCR-001), and `coding-loop/FR-456` keeps the lander's
  K-batch, calling this split for its red branch.
- The landing push and its leases (`coding-loop/FR-649`), the `train/`
  intake (`coding-loop/FR-599`) and the lander start (`coding-loop/FR-598`).
- Who may push or approve: an express and an approval keep the grants
  they need today; this change records them.
- The setting of a product other than Lagrange: RESHER's `.gatehouse.exs`
  is read-only to agents (`resher@2db917e6:config/readonly_paths.txt:20`),
  so `land: [proof: :remote, settle_s: 300, max_wait_s: 1200, approve:
  ["mix", "resher.approve", :change, "--commit"]]` is a person commit there,
  followed by a pin raise past this change (its pin is
  `resher@2db917e6:mix.exs:149`). Axonn's the same.
- A proof gate on the mirror that refuses an unproved push of main: the
  draft `prove-a-products-main-push-by-a-green-remote-prepush`.
- Which further reds are the host's and not the tree's: the draft
  `requeue-a-landing-red-on-a-harness-fault`. The overload verdict, a
  partition killed with 137 and a step red on the base too are this
  change's (SCR-001).
- Retiring `~/orch/trainq.sh` itself: that is the orchestrator's act once
  task 4.1 has measured the platform run.

## Metric

- `prepush_runs_per_landed_lane`: prepush runs started for trains
  (queue, hand and express, bisection halves and reruns included) over
  the lanes those trains landed, in the window. Baseline 7 runs over 18
  landed lanes = 0.39 for trains 12b, 13 and 14 on 2026-11-24 (design.md,
  Evidence). Target: lower, falsified by a week whose figure is higher
  than the week before the change landed with no express train in it.
- Trains in flight at once per repository, from the flight records:
  target at most 1 outside an express, falsified by two overlapping
  non-express flight rows of one repository in the land log.

## Impact

- gatehouse_openspec: `Gatehouse.OpenSpec.Land` (train forming,
  holds, requeues, express, status, the figure); new
  `Gatehouse.OpenSpec.Land.Flight` and `Gatehouse.OpenSpec.Land.Train`;
  `Gatehouse.Config` reads `land: [settle_s:, max_wait_s:, train_refs:,
  approve:]`.
- lagrange_loop: `Lagrange.Loop.Watch` starts the lander only when no
  flight is live (after `coding-loop/FR-598` lands); the vitals flow group
  carries the figure.
- lagrange_ops: `mix lagrange.land --batch`, `--prepush` and `--train`
  take and release the flight.
- lagrange_ops: `Ops.LoopRehearsal.rejected/2` and `mix lagrange.land
  --rehearsal-set FILE`.
- `./.gatehouse.exs`: `land: [settle_s: 300, max_wait_s: 1200,
  rehearsal_set: ["mix", "lagrange.land", "--rehearsal-set", :out]]`.
- docs: `docs/agents/gates.md` (the landing paragraph), the orchestrator
  skill's train section.
