# lagrange_boundary usage rules

`use Lagrange.Boundary` is `use Boundary` whose `exports:` are read from the
moduledoc tiers of the boundary's modules (`platform/FR-144`).

- Put `use Lagrange.Boundary` where the package had `use Boundary`, with the
  same options less `exports:`. It raises on `exports:`.
- Publish a module by tagging it: `@moduledoc tier: :public` (or
  `tier: :extension`) beside its moduledoc text. An untagged module is
  internal and Boundary refuses a call to it from another boundary.
- Fix a refused call with a tier on the callee, a `deps:` entry on the
  caller's boundary, or a move; never with `check: [in: false, out: false]`. (check: package_surface)
- Keep `use Boundary, classify_to: ...` for Mix tasks; `Lagrange.Boundary`
  declares boundaries, it does not classify modules.
- Add `{:lagrange_boundary, path: ..., runtime: false}` to the package's deps;
  the macro runs at compile time only.
