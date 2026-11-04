## 1. Finding

- [ ] 1.1 Collect each open contract's added resources and each open change's uses (backticked modules outside fenced code through `SpecRefs`, relationship destinations), report a use whose adder is unreachable through `depends_on` and two adders of one module, and add the adder with `--fix`; verify `verification/FR-1015/S1`, `S2`, `S3` and `S4`; oracle: checking direct dependencies instead of the closure fails S2.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate infer-dependencies-from-contracts --strict`.
