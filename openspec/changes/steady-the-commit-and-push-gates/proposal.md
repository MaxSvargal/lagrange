## Why

Landing Axonn's placement fix on 2026-11-08 lost hours to the gates rather than to the code.

- `mix precommit` failed `source_rules`, `lint.examples` and `axonn.observability.check` with "`Axonn.Product` is not a Spark DSL module". Each step passed when run alone.
- A commit whose hook failed left the git index empty, so the next commit would have recorded the deletion of every file.
- Lagrange's own push ran a ten-minute prepush, and main moved meanwhile, so the push was rejected as non-fast-forward and had to be rebased and pushed again.

## What Changes

- **A product module is loaded before its definition is read.** `Lagrange.Config` reads the configured product's DSL after ensuring the module is loaded. A gate's verdict then no longer depends on which step happened to load the module first.
- **A failed commit hook leaves the index as it found it.** First find which step rewrites it, then make that step work on a copy.
- **A push whose prepush passed retries onto a moved main.** It rebases, reruns only the steps whose inputs the rebase changed (recorded passes are keyed by tree), and pushes again, up to a bound.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: a precommit verdict is the same whichever step runs first; a failed hook keeps the index; a green push survives a moved main.

## Impact

- `lagrange_resource`: `Lagrange.Config.product_name/0` and `product_fact/2`.
- `gatehouse`: the commit hook path that empties the index (to be found by 2.1); the push path in `.githooks/pre-push` and `mix prepush`.
- Products: Axonn's precommit passes without the preload workaround.

## Non-Goals

- Making prepush faster.
- A merge queue service.

## Assumptions

- The product module compiles into the code path that the gate VM uses. The race is about loading the module, not about its absence.
