# Changelog

## Unreleased

- Depends on `lagrange_boundary` at compile time: the package boundary is `use Lagrange.Boundary` with Boundary's checks on, no longer opted out, and exports the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).

- The fold's marks take `config :lagrange_canvas, attribute_prefix:`, `data-lagrange` by default (`LagrangeCanvas.Fold.attribute/1`, `platform/FR-274`). A product whose stored designs carry another prefix sets it; Axonn sets `data-axonn`.

### Breaking

- `lagrange_canvas/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeCanvas.Fold.Scanner.marker/0` and
  `LagrangeCanvas.Vocabulary.properties/0`.
