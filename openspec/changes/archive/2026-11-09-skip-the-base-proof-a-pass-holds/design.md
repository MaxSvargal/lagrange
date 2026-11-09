## Context

`Preflight.red_base/2` adds a scratch worktree at the base and runs the finish gate in it. `Gatehouse.Gates.passed?/3` reads the gate's ledger for a recorded full pass at a commit (`testing/FR-940`), and the mirror's `green` ref, once fetched into the loop checkout as `refs/remotes/origin/green`, names a commit a prepush passed (`deployment/FR-258`).

## Decisions

### D1. Two proofs, both read locally

The base is proven when `Gatehouse.Gates.passed?(finish_gate, sha, root)` holds, or when the base resolves to the commit `refs/remotes/origin/green` resolves to in the same checkout. Nothing is fetched: a missing ref is an unproven base, and the gate runs.

### D2. The skip is named

The preflight prints one line, `base <sha> already proven by <green|the finish gate ledger>; finish gate skipped`, so a person reading the log sees why no gate ran. It returns no findings, as a pass does.

## Enforcement

- `coding-loop/FR-239/S1` to `S3`: `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs`, a scratch repository whose finish function sends itself a message when called.
