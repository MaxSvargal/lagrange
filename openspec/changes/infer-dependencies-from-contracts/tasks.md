## 1. Inferred dependencies

- [ ] 1.1 Expose reading module refs from any text in `SpecRefs`, parse contracts through `Gatehouse.OpenSpec.Metadata`, collect each open contract's added resources and each open change's uses, resolve against the exact names of `ScenarioLinks.definitions/3`, report a use whose adder is unreachable through `depends_on` and two adders of one module, wire the finding into `mix gatehouse.openspec.status` and `OpenSpec.checks/0`, and add the adder with `--fix` after the cycle check; verify `verification/FR-1022/S1` to `S6`; oracle: checking direct dependencies instead of the closure fails S2, and resolving through `SpecRefs`' segment matcher passes S5's A.

## 2. Locks and owners

- [ ] 2.1 Add `mix gatehouse.openspec.locks` with `--json`, deriving shape locks from `modified` and `removed` resources and write locks from `writes:`; accept `writes:` in the contract grader and the `lagrange` contract template, exiting 3 on a module neither on the base nor added; warn on a `critical` contract without `writes:`; verify `verification/FR-1025/S1` to `S4`; oracle: taking a shape lock for `added` resources prints a lock on S1's `App.Stock.Lot`.
- [ ] 2.2 Add `owners:` to the `openspec:` defaults and the owner check in `approve` by the longest prefix; verify `verification/FR-1019/S1`, `S2` and `S3`; oracle: checking write locks as well as shape locks refuses S3.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate infer-dependencies-from-contracts --strict`.
