## Why

On 2027-01-01 no change of the product loop landed for four hours. One run held the land lock from 08:05 while its gate waited for a seat as a lane's run does, and a finished run behind it was ended after 1883 s of silence:

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex:3552`: the watch excuses a silent run only by its newest event, and the landing of a whole change records none before it waits for the lock.
- `packages/lagrange_loop/lib/lagrange/loop/land.ex:97`: a landing holds the lock for its whole turn, yet its mix runs ask the host for the seat class `lane`, the last one served.

## What Changes

- **`coding-loop/FR-10474`** (modified): a run whose branch stands in the land queue behind another branch's live landing is left alone, whatever its newest event and however long it waits.
- **`coding-loop/FR-12499`** (added): the mix runs of a landing that holds the lock ask for the seat class `land`.

## Non-Goals

- The silence bounds of a run that waits for anything else stay as they are, and so do those of the run that holds the lock.
- The order of the land queue and the steps of a landing stay as they are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-10474`, ADDED `coding-loop/FR-12499`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` and `land.ex`.
- Hosts: a converge of the loop hosts brings the watch; a product's runs take the seat class with its next pin.

## Consumers

- Each run that finished its change while another one lands: it lands in its turn instead of ending failed.
  Cost: a landing goes before the lane runs of its host.
  Escape hatch: `LAGRANGE_MIX_CLASS` set for the loop's unit wins.

## Metric

| Item | Baseline (2027-01-01) | Target |
|---|---|---|
| Runs ended while another branch held the land lock | 1 of 1 that waited past 1800 s | 0 |
