## Why

The preflight of `coding-loop/FR-021` runs the whole finish gate, `prepush`, about 50 minutes, on the base before every loop run, even when that exact commit is already proven. The loop host proves each landed `main` and moves `green` (`deployment/FR-258`), so most bases are proven before a run starts, and the person waits for a proof that exists.

## What Changes

- `Lagrange.Loop.Preflight` skips the finish gate on the base and says why in one line when the base commit is the commit of `refs/remotes/origin/green` in the loop checkout, or the finish gate's ledger records a pass at that commit (`coding-loop/FR-239`).
- An unproven base runs the gate as before.

## Non-Goals

- Fetching `green`: the check reads only what the checkout already holds.
- Changing the gate that runs, or the findings of a red base.

## Impact

- `packages/lagrange_loop`: `lib/lagrange/loop/preflight.ex`, `test/lagrange/loop/preflight_test.exs`.
- Capability: `coding-loop`.

## Consumers

- Every loop run: a proven base starts without the 50-minute wait.
  Cost: a `green` ref in the checkout that is stale only means the gate runs, never that a red base passes; a ledger row is written by a full pass only.
  Escape hatch: delete `refs/remotes/origin/green` or the ledger row to force the proof.
