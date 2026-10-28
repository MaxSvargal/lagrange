## Why

Lagrange's gate never builds a product. A framework change that breaks
axonn or Reelsberry is found at their next pin bump, days later, by someone
who did not make it. No hosted CI runs: the repo is on GitHub, where jobs
have not started since 2026-09-14 for billing, and `.gitlab-ci.yml` has
no GitLab remote to run on. The gate that does run is the local
`.githooks/pre-push` (`mix prepush` on a push to `main`).

Both products already resolve Lagrange from `LAGRANGE_PATH` when it is set
(Reelsberry `lagrange.exs`, axonn's promoted tests), so a canary needs no
pin edit.

Depends on: none.

## What Changes

- `mix lagrange.canary` reads the product checkouts from `ops/canary.exs`
  (a path or a git URL and ref per product), and for each runs `mix
  deps.get`, `mix compile --warnings-as-errors` and `mix precommit` with
  `LAGRANGE_PATH` set to this checkout.
- It prints one `ok|fail PRODUCT STEP` line each, with the first failing
  output; `--json` prints the same.
- `mix prepush` runs it as a report step: a broken product is printed with
  the Lagrange commit, and does not fail the push.

## Non-Goals

- Blocking Lagrange pushes on a product. The one-pin fallbacks exist so a
  product can lag a pin.
- Running the products' full suites. `precommit` is the product's own
  fast gate.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-295`, the products are built at Lagrange
  HEAD before a push to main.

## Impact

One mix task in `ops/`, `ops/canary.exs`, one prepush report step.

## Consumers

- axonn and Reelsberry, which are the products it builds.

Cost: two product compiles per trunk push. Escape hatch: `LAGRANGE_CANARY=0`
skips it, printed in the step line.
