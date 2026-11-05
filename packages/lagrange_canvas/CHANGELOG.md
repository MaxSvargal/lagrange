# Changelog

## Unreleased

### Breaking

- `lagrange_canvas/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeCanvas.Fold.Scanner.marker/0` and
  `LagrangeCanvas.Vocabulary.properties/0`.
