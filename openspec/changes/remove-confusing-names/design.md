## Context

`lagrange_platform` has 126 references in 61 files, and dependents at `apps/axonn/mix.exs:72` and `apps/reelsberry/mix.exs:40`. `Lagrange.Product.Upgrade.run` takes `{commit, step}`, `rename/2` is at `upgrade.ex:47`, `move_config` at `:433`, and `rename_old_names` at `:67` is Axonn only. A dep swap precedent is at `lagrange_gen.upgrade.ex:298`. No generic package rename step exists. The old-names gate is an Axonn allowlist.

## Goals / Non-Goals

**Goals:** a person guesses a module's package right. **Non-Goals:** renaming everything that could be better.

## Decisions

### D1. `lagrange_deploy`

It matches the `deployment` capability and says what it does. Rejected: `lagrange_provision`, since it also deploys. Rejected: renaming the other side to `lagrange_app_hosting`, since Hosting is the larger, product-facing surface and has more references.

### D2. `lagrange_platform` goes rather than being renamed

It has no code. Dependents name real packages. The starter's list of deps comes from the `lagrange_kernel` installer. Rejected: keeping it as a convenience meta-package, since its name is what misleads.

### D3. The rename step

`Lagrange.Product.Upgrade.rename_package(old, new, modules: %{...})` wraps `rename/2`, `move_config` and the dep swap. Package removal uses the same step with `new: nil`, with the replacement deps listed.

### D4. Task names

| Old | New |
|---|---|
| `effects.check` | `gatehouse.effects` |
| `services.outdated` | `gatehouse.services` |
| `lagrange.maintain` | `gatehouse.maintain` |
| `lagrange.gen.extension` | `lagrange_gen.gen.extension` |
| `lagrange_platform.install` | `lagrange_kernel.install` |
| `lagrange.host.playbook` | `host.playbook` |

Old tasks print the new name and run for one release, on the deprecation date rule of `testing/FR-300`.

### D5. Enforcement

| Rule | Mechanism |
|---|---|
| Namespace follows package | `FR-095` step over `Gatehouse.PackageSurface` |
| Old names do not return | Old-name gate, widened from the Axonn allowlist |
| Upgrade works | `FR-096` tests, run on a copy of Reelsberry |

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Product.Upgrade.rename/2`, `move_config` | Adopted inside the new step. |
| `lagrange_gen.upgrade.ex:298` dep swap | Adopted. |
| `old_names.tsv` | Adopted with new rows and dates. |
| `mix phx` | Adopted as the model for `mix lagrange`. |
| `Mix.Tasks.Help` | Considered, rejected because it lists every task. |

## Risks / Trade-offs

- [A wide rename conflicts with in-flight changes] → It lands after the other changes here, as one scripted commit that can be rerun.
- [Hosts name `lagrange_host` paths] → Task 3.2 checks the deploy's remote paths, which keep their names unless they say `lagrange_host`.
- [The atom `:lagrange_platform` keeps the name alive] → Accepted, and recorded with a comment on the fallback.

## Migration Plan

1. Fonts. 2. Upgrade step. 3. `lagrange_platform`. 4. Namespaces. 5. Deploy rename. 6. Task names. Each is one commit, and products take the pin at the end. Rollback is the previous pin.

## Open Questions

None that change what gets built.
