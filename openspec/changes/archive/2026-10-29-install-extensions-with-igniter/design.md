## Context

Igniter resolves `mix igniter.install <package>` to the task
`<package>.install`. The existing tasks follow that, except
`Mix.Tasks.Lagrange.Install` in `lagrange_gen`.

## Decisions

- **Derive, don't copy.** With the contract, routes, queues, crons,
  domains and migrations come from the registered extension. The installer
  writes only the `extensions` entry and config keys, so it has little to
  keep in sync.
- **Codemods over templates for shared files.** Replacing `mix.exs` loses a
  product's own deps; `Igniter.Project.Deps` and `Igniter.Project.Config`
  edit in place.

## Reuse record

- `Igniter.Code.Module`, `Igniter.Project.Config`, `Igniter.Project.Deps`.
- The `extensions` section and `config_keys/0` from the contract.
- `mix lagrange.gen.extension` scaffolds the installer with the package.

## Enforcement

Tests keyed `platform/FR-074/S1`, `S2` run each installer with
`Igniter.Test` over a fixture product.

## Risks / Trade-offs

- **Spark DSL edits by codemod are fragile.** Mitigation: the installer
  edits only the `extensions` list, a plain list in one section.
