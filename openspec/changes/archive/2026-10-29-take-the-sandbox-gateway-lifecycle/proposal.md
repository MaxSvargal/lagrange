## Why

The product repository's change `let-sandboxes-outlive-a-deploy` moved the
sandbox gateway into a unit of its own and is its record: proposal, design,
tasks and evidence. It was archived in the product after the framework left,
so its `deployment` deltas never reached this repository's spec, and the
`confinement` role and `gateway.sh` here already cite `deployment/FR-091`.
The product also took ex_sandbox `d7776fe`, whose boundary contract lists
`ExSandbox.Gateway` as public; the packages here still pin `b3f4b5e`.

## What Changes

- New: `deployment/FR-091`, the sandbox gateway's own lifecycle.
- `deployment/FR-015` names `nft` where it named `pasta` and `/dev/net/tun`,
  which the gateway's carrier replaced.
- `lagrange_browser` and `lagrange_model_access` take ex_sandbox `d7776fe`.

## Non-Goals

- Changing host role or script code. The gateway unit, `release.sh` and
  `gateway.sh` already hold; the product's promoted
  `gateway_lifecycle_test.exs` reads them through its Lagrange checkout.
- Archiving or editing the product's change.
