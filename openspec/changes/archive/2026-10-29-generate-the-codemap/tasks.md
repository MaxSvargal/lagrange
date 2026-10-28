## 1. Generate

- [x] 1.1 The task and its check step. Verify: tests keyed `testing/FR-301/S1`, `S2`; oracle: the row text.
  - Decided 2026-10-29: every fact is read from source, so the check needs no compiled code: a package row's text is the first sentence of its `mix.exs` `description:` (six Lagrange packages have no module named after the app, and every package declares a description), a context row's is the first sentence of the context module's `@moduledoc` in `<lib>/<context>.ex`. Context rows come from the `brief:` settings, so a project without one maps its packages alone. Layers come from `codemap: [layers:]` (the layer-file format `gatehouse.graph` reads) for packages and from the contexts file for contexts. The step ships built in as `Gatehouse.Steps.step(:codemap)`; Lagrange scopes it to the codemap, the packages' `mix.exs`, `ops/layers.exs` and the generator.
- [x] 1.2 Lagrange's codemap table switched. Verify: `--check` passes. {no-behavior: docs}
  - Decided 2026-10-29: the generated rows replace the hand table's "What lives there" and "Capability" columns; the layer and rank prose below the table stays hand-written.
