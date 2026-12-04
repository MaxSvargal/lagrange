# Changelog

## Unreleased

- `Lagrange.Boundary`: `use Lagrange.Boundary` is `use Boundary` whose `exports:` are the modules of the boundary tagged `tier: :public` or `tier: :extension`, read from the package's `lib` sources (`platform/FR-144`). A module defined under `if Code.ensure_loaded?(...)` is exported only when the dependency is loaded, so Boundary never sees an export that was not compiled.
