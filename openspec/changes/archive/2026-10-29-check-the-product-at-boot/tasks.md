## 1. Boot check

- [x] 1.1 Load the declaration in `boot!/0` and raise naming the key when it is unset or not a declaration; fold a check list and report all failures. Verify: tests keyed `platform/FR-068/S1`, `S2`, `S3`, `S4` pass; oracle: boot outcome and message text.
  - Decided 2026-10-29: the product check is the loader inside `check!/1`, not an entry of the list; every check takes the declaration, or `nil` when it did not load, so a missing product and the other failures land in one raise. `check!/1` is public so a test (and the extension contract) hands it a list; `boot!/0` passes `@checks`.
  - Fault injection 2026-10-29: reporting only the first failure turns both `platform/FR-068/S3` tests red.
- [x] 1.2 Add `Lagrange.Storage.Repository.Guard` first in `children/3`, dropping a product child with the same id. Verify: the `children/3` test lists it first; test keyed `platform/FR-068/S5`.
  - Decided 2026-10-29: `children/3` cannot see the product's own list (axonn prepends its guard to the result), so it cannot drop that child. The platform's guard takes the id `:repository_guard` instead; both entries return `:ignore`, the supervisor starts, and nothing stays running. axonn deletes its entry in `rely-on-the-shared-boot-check`.

## 2. One name

- [x] 2.1 `product_name/0` falls back to `Declaration.identity().name`; MCP `serverInfo.name` and the admin `data-app` read it. Verify: tests keyed `platform/FR-069/S1`, `S2`; oracle: rendered strings.
  - Decided 2026-10-29: the resolution lives in `Lagrange.Config.product_name/0` (`lagrange_resource`, beside `product_app/0`), reading the identity name from the configured product's DSL; `Lagrange.Platform.Config.product_name/0` delegates to it. The engine depends on the platform only in test, so `Lagrange.Engine.Mcp` cannot call `Declaration`.
  - Decided 2026-10-29: the identity mail's brand and "an organization on X" read `product_name/0` too, so the override wins in mail. The sender name stays `identity_from:`'s, which the operator sets explicitly.
  - Decided 2026-10-29: the sign-in banner (`auth_overrides.ex`, compile time) shows `product_name:` when configured and no text otherwise: the product module is not compiled when the kit compiles, and no name beats a wrong one. The page title carries the declared name.
- [x] 2.2 Update the platform README and the package CHANGELOG under Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
  - Decided 2026-10-29: `lagrange_platform` had no CHANGELOG; this change starts one.
