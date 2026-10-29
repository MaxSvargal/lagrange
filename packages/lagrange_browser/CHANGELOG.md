# Changelog

## Unreleased

### Breaking

- The template recorder's page globals are `window.__lagrange*`, and the
  molecule scenario reads `LAGRANGE_MISE_APT` (`deployment/FR-099`).
- Removed, as nothing in Lagrange or its products calls it:
  `LagrangeBrowser.Render.Resources.max_resources/0`.
