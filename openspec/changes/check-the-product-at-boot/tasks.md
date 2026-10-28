## 1. Boot check

- [ ] 1.1 Load the declaration in `boot!/0` and raise naming the key when it is unset or not a declaration; fold a check list and report all failures. Verify: tests keyed `platform/FR-068/S1`, `S2`, `S3`, `S4` pass; oracle: boot outcome and message text.
- [ ] 1.2 Add `Lagrange.Storage.Repository.Guard` first in `children/3`, dropping a product child with the same id. Verify: the `children/3` test lists it first; test keyed `platform/FR-068/S5`.

## 2. One name

- [ ] 2.1 `product_name/0` falls back to `Declaration.identity().name`; MCP `serverInfo.name` and the admin `data-app` read it. Verify: tests keyed `platform/FR-069/S1`, `S2`; oracle: rendered strings.
- [ ] 2.2 Update the platform README and the package CHANGELOG under Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
