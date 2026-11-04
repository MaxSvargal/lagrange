## ADDED Requirements

### Requirement: `platform/FR-107` — the web kit run as its own project builds outside a product's deps

When `lagrange_web_kit` is the Mix project and runs from a product's
`deps/lagrange` checkout, its build path SHALL be `_build/lagrange_web_kit`
beside the product's `deps`, never a directory inside `deps`. In the Lagrange
workspace its build path SHALL stay the package's own `_build`.

#### Scenario: from a product's deps the kit builds under the product's _build {#platform/FR-107/S1}
- **WHEN** the kit's `mix.exs` is loaded as the project from `<product>/deps/lagrange/packages/lagrange_web_kit` with no `deps` beside the checkout's packages
- **THEN** `Mix.Project.build_path/0` is `<product>/_build/lagrange_web_kit/dev`

#### Scenario: in the workspace the kit builds in its own _build {#platform/FR-107/S2}
- **WHEN** the kit's `mix.exs` is loaded as the project from a checkout that has `deps` beside its packages
- **THEN** `Mix.Project.build_path/0` is the package's `_build/dev`
