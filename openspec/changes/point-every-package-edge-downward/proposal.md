## Why

Three package edges point up the layers, and the runtime kernel carries
development tools. `lagrange_kernel` depends on `lagrange_host`, the deploy
tooling with 264 Ansible files (`packages/lagrange_kernel/mix.exs:125`,
`runtime: false`), for two things a release never runs: the
`mix lagrange.host.playbook` task
(`lib/mix/tasks/lagrange.host.playbook.ex`, which calls
`LagrangeHost.Playbook` at :27-82) and a pin check in the upgrader
(`lib/lagrange/product/upgrade.ex:924`). `lagrange_payments` and
`lagrange_ai` (layer `library` and `platform_client`) depend on
`lagrange_gen` (layer `tenant_runtime`), optionally, for their
installers (`lagrange_payments/mix.exs:80`, `lagrange_ai/mix.exs:47`):
about 90 `LagrangeGen.*` calls in
`lib/mix/tasks/lagrange_payments.install.ex` and the two
`lagrange_ai.install.*` tasks.

The product upgrader is 3,605 lines of dated codemods inside the kernel
(`lib/lagrange/product/upgrade/`: `connection.ex` 728, `layout.ex` 678,
`config_prune.ex` 633, `test_helper.ex` 619, `defaults.ex`, plus
`upgrade.ex` 653), 11% of the kernel's 31,777 `lib` lines (MEASURED
2026-11-05). It names modules of packages above the kernel, so three of
the five `reaches` rows in `ops/layers.exs:25-58` exist only for it
(`upgrade/connection.ex`, `test_helper.ex`, `layout.ex`), and the kernel
compiles 10 files that name Igniter or Sourceror.

The layers file also disagrees with the graph: `lagrange_engine` sits in
`framework` (`ops/layers.exs`, `framework:` list) while at runtime it
depends only on `lagrange_resource`, and needs kernel, billing and
storage only in its tests (`packages/lagrange_engine/mix.exs:93-99`). The
layers check counts source references, not `mix.exs` edges, so none of
the wrong-way edges above fails it.

## What Changes

- **A dev-only package, `lagrange_devtools`,** above the kernel and the
  deploy package. It holds the product upgrader and the host playbook
  writer. Products list it `only: :dev`; `mix lagrange.upgrade` and
  `mix lagrange.host.playbook` keep their names.
- **The kernel drops its deploy and Igniter edges.**
- **Installers compose generators by name.** The payments and AI
  installers' generation moves into `lagrange_gen` as
  `lagrange_gen.gen.payments` and `lagrange_gen.gen.ai_chat` and
  `gen.ai_assistant`; each package's `install` task composes the gen
  task by name, and the optional `lagrange_gen` edges go.
- **The layers check reads `mix.exs` edges.** A dependency on a package
  in a higher layer fails, optional and `runtime: false` included.
- **The engine moves to the `platform` layer,** where its graph puts it.

## Non-Goals

- Renaming `lagrange_host`. `remove-confusing-names` renames it to
  `lagrange_deploy` first; this change uses whatever name it has then.
- The `lagrange_test_kit` and `lagrange_host/molecule.ex` reaches. The
  first belongs to `take-test-code-out-of-lib`; the second is a
  dev-and-test seam with a stated reason.
- Expiring old upgrade steps. The package move makes that a later,
  separate decision.

## Metric

- Wrong-way package edges: 3 today; target 0.
- `reaches` rows in `ops/layers.exs`: 5 today; target 2 or fewer.
- Kernel `lib` lines: 31,777 today; target about 28,200 (minus the
  upgrader and the playbook task).
- Kernel files naming Igniter or Sourceror: 10 today; target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-154` and `platform/FR-155`.

## Impact

- New `packages/lagrange_devtools`; `packages/lagrange_kernel` (upgrader,
  playbook task, `mix.exs`).
- `packages/lagrange_gen`: three generators; `lagrange_payments`,
  `lagrange_ai`: thin installers, `mix.exs`.
- `ops/layers.exs`: the engine's row, three `reaches` rows gone.
- `gatehouse`: the `Gatehouse.Graph` layers check reads `mix.exs` edges
  (`packages/gatehouse`, test `layer_edges_test.exs` for `platform/FR-155/S1` and `S2`).
- Axonn, Reelsberry: add `{:lagrange_devtools, only: :dev}`, written by
  the last upgrade the kernel runs.
