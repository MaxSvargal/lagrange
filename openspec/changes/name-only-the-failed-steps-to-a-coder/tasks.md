## 1. Failed first, skipped apart

- [ ] 1.1 Gatehouse's summary line lists `:failed` results before `:blocked` ones; `packages/gatehouse/test/gatehouse/gates_test.exs` asserts the order (`coding-loop/FR-525`).
- [ ] 1.2 Rewrite `coding-loop/FR-525/S2` in `gate_unnamed_red_test.exs` first: `1 failed, 1 skipped: credo, dialyzer` gives one finding, `credo`, and `failing == ["credo"]`; red until `Gate.parse/2` takes the first N names. Then add S5 for the not-run list in the resume prompt. {tier: standard}
