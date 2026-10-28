## 1. Delete

- [ ] 1.1 Per package, the canary's unresolved-call list run against a branch with the unused functions removed. Verify: `mix lagrange.canary` passes for axonn and Reelsberry. {no-behavior: deletion of uncalled code}
- [ ] 1.2 Baselines lowered with `--write`. Verify: the summed `surface.baseline` rows fall below 200, and the 8 `Axonn.` rows are gone. {no-behavior: baseline rows}
