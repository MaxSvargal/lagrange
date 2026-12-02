# Changelog

## Unreleased

- Depends on `lagrange_boundary` at compile time: the package boundary is `use Lagrange.Boundary` with Boundary's checks on, no longer opted out, and exports the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).

- The egress proxy's refusal header is `x-lagrange-refused`, and the template recorder reads it (`platform/FR-274`).

- `BrowserSandbox.open/2` and the render engine (`Render.Browser`) take `:admission_wait_ms`, passed to the admission module as `admit(mechanism, sandbox, wait_ms: ms)`; the render engine never waits past what is left of its budget. Without it a full host held a render for the admission's whole wait, 15 minutes in production.
- The molecule converge writes the platform's `LAGRANGE_*` names (`deployment/FR-099`).
- Sandbox names, the recorder image and capture workspaces say `lagrange` (`deployment/FR-121`).
- A browser sandbox is provisioned `listed: false`, so it stays out of
  `list_running/0` and a reconcile pass neither terminates nor stops it.
### Breaking

- `lagrange_browser/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- The template recorder's page globals are `window.__lagrange*`, and the
  molecule scenario reads `LAGRANGE_MISE_APT` (`deployment/FR-099`).
- Removed, as nothing in Lagrange or its products calls it:
  `LagrangeBrowser.Render.Resources.max_resources/0`.
- The `browser` role reads `package.json` on the controller, at `lagrange_browser_package`,
  in place of `lagrange_browser_sources` on the host, so a host converges without a
  framework checkout.
