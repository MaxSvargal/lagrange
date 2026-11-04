# Changelog

## Unreleased

- The molecule converge writes the platform's `LAGRANGE_*` names (`deployment/FR-099`).
- Sandbox names, the recorder image and capture workspaces say `lagrange` (`deployment/FR-121`).
- A browser sandbox is provisioned `listed: false`, so it stays out of
  `list_running/0` and a reconcile pass neither terminates nor stops it.
### Breaking

- The template recorder's page globals are `window.__lagrange*`, and the
  molecule scenario reads `LAGRANGE_MISE_APT` (`deployment/FR-099`).
- Removed, as nothing in Lagrange or its products calls it:
  `LagrangeBrowser.Render.Resources.max_resources/0`.
- The `browser` role reads `package.json` on the controller, at `lagrange_browser_package`,
  in place of `lagrange_browser_sources` on the host, so a host converges without a
  framework checkout.
