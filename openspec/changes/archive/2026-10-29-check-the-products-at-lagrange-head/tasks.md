## 1. Canary

- [x] 1.1 `mix lagrange.canary` with `ops/canary.exs` and `--json`. Verify: tests keyed `testing/FR-295/S1`, `S2`; oracle: the failing fixture's line names the step.
  - Decided 2026-10-29: each product is `[git: source, ref: ref]`, the source a URL or a path relative to the checkout; the products' GitHub remotes at `main`. A product stops at its first failing step (`fetch`, `deps.get`, `compile`, `precommit`), whose last 30 lines are printed. Products build side by side, each in a kept clone under `tmp/canary/<product>` so its `deps` and `_build` stay warm; the inherited `MIX_*` and `LAGRANGE_PREPUSH` are unset in the product's commands.
  - Decided 2026-10-29: the design's "skip a product whose used packages the diff did not touch" is left out; a warm clone keeps the cost to an incremental compile and the product's own precommit.
  - Operator: the first run against the real remotes (axonn over ssh, Reelsberry over https, whose `main` was not on GitHub on 2026-10-29 and so reads `fail reelsberry fetch` until it is) is not run here.
- [x] 1.2 The prepush report step. Verify: `mix gates.check` passes and `docs/agents/gates.md` lists the step.
  - Decided 2026-10-29: `canary` needs only `compile` and starts at once (`after: []`), beside the suites, so it never holds a test step back; it always passes.
