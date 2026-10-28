## 1. Canary

- [ ] 1.1 `mix lagrange.canary` with `ops/canary.exs` and `--json`. Verify: tests keyed `testing/FR-295/S1`, `S2`; oracle: the failing fixture's line names the step.
- [ ] 1.2 The prepush report step. Verify: `mix gates.check` passes and `docs/agents/gates.md` lists the step.
