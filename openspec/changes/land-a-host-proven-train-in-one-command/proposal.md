## Why

Landing a train the host proved is still five hand steps for the
orchestrator: copy the records patch from the loop host (the hand-back does it for a lane,
`packages/gatehouse/lib/gatehouse/handback/host.ex:106`), check out the
merged train commit, run `mix gatehouse.passed.import prepush MERGED --from
dev1@130.17.17.61:/home/dev1/prepush/lagrange --patch PATCH`, push the
mirror's `main` and `green` with leases, and push the origin's `main` with
a lease. Each step is a chance to push a tree no prepush proved, to forget
a lease, or to leave a worktree behind. `mix lagrange.land --batch`
(`coding-loop/FR-359`, `ops/lib/land_batch.ex:210`) proves a batch on the Mac's heavy queue; it does not
take a pass the host already made. Small changes also wait for a big
train: nothing builds one on a clock (owner, 2026-11-20).

## What Changes

- **Land a host-proven train in one command** (`coding-loop/FR-649`).
  `mix lagrange.land --prepush SHORT` or `--train BRANCH` waits on the host
  run, refuses unless it is green, imports the pass with its records patch
  in a throwaway worktree, records it in the caller's ledger, and with
  `--push` moves the declared refs by compare-and-swap through the hooks.
  A rerun is idempotent. A new `land: [publish:]` setting in
  `.gatehouse.exs` declares the only remotes and refs it may push.
- **A train cadence** (`coding-loop/FR-650`). `land: [cadence_hours: N]`
  makes the land queue overdue when its oldest entry waited N hours;
  `mix gatehouse.land status` names it and what holds it, and the watch
  starts the lander for it however small it is.

## Non-Goals

- Who may push. `--push` is given by a person or a session that holds the
  grant (standing permission 4); without it the command prints the pushes.
- `--no-verify` or any hook bypass: the pushes run through the pre-push
  hook, which checks the ledger row this command records.
- Starting a prepush. The command lands a run that exists; `mix
  gatehouse.handback` and the train intake of
  `land-green-lanes-in-host-trains` start them.
- The seat checkout of `coding-loop/FR-1285`: the import reads the
  `handback:` path until that lands.
- Batching, bisection and the Mac heavy queue (`coding-loop/FR-359`,
  `prove-landings-in-measured-batches`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: ADDED `coding-loop/FR-649` and `coding-loop/FR-650`.

## Impact

- lagrange_ops: `mix lagrange.land` gets `--prepush` and `--train`; a new
  `Ops.Land.Host` module.
- gatehouse: `Gatehouse.Handback.Host` exposes its records-patch path,
  fetch and ssh reader for reuse; `Gatehouse.Config` accepts `land:`.
- gatehouse_openspec: `Gatehouse.OpenSpec.Land` gets `overdue/3` and the
  `overdue:` status line.
- lagrange_loop: the watch starts the lander for an overdue queue after
  `land-green-lanes-in-host-trains` puts the lander in the watch.
- `.gatehouse.exs`: `land: [publish: ..., cadence_hours: 6]`.

## Metric

- Hand steps per host-proven landing: 5 commands on 2026-11-20 (scp,
  checkout, import, two pushes); target 1, falsified by a landing in the
  decision log that ran any of them by hand.
- Hours a queued train entry waits: target under `cadence_hours`, read
  from the queue's `queued` stamps against the landing outcomes.
