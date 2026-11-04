## 1. Base

- [ ] 1.1 Add the `base:` setting and one resolver (`base:`, then `GATEHOUSE_BASE_REF`, then `main`) with the on-base test; verify `verification/FR-1003/S3`, `S4` and `S5`; oracle: with `base: "develop"` unset, S3's step compares against `main` and finds nothing.

## 2. Diff checks

- [ ] 2.1 Add `Gatehouse.SourceRules.TestIntegrity` over the resolved base, with the actor from `GATEHOUSE_ACTOR`; verify `verification/FR-1002/S1`, `S2` and `S3`; oracle: one more `assert` line added in S1 turns the block into a pass.
- [ ] 2.2 Add the `:readonly` step and its `readonly:` setting, and make `mix gatehouse.install` write `.gatehouse.exs` into it; verify `verification/FR-1003/S1` and `S2`.
- [ ] 2.3 Add `Gatehouse.OpenSpec.TaskLedger` and `tick_requires:`; verify `verification/FR-1004/S1` and `S2`; oracle: the same diff with `GATEHOUSE_ACTOR` unset reports and ends `warned`.
- [ ] 2.4 Export `GATEHOUSE_ACTOR=agent` from the plugin's `precommit.sh`; verify the plugin test sees it in the step's environment.

## 3. Base failures

- [ ] 3.1 Add `--base` to `mix gatehouse.run`, the scratch worktree run of failed steps and the per-commit cache; verify `verification/FR-1005/S1`, `S2` and `S3`.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate grade-what-an-agent-changed --strict`.
