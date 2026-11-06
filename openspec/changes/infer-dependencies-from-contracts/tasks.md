## 1. Inferred dependencies

- [ ] 1.1 Expose reading module refs from any text in `SpecRefs`, parse contracts through `Gatehouse.OpenSpec.Metadata`, collect each open contract's added resources and each open change's uses, resolve against the exact names of `ScenarioLinks.definitions/3`, report a use whose adder is unreachable through `depends_on` and two adders of one module, wire the finding into `mix gatehouse.openspec.status` and `OpenSpec.checks/0`, and add the adder with `--fix` after the cycle check; verify `verification/FR-1022/S1` to `S6`; oracle: checking direct dependencies instead of the closure fails S2, and resolving through `SpecRefs`' segment matcher passes S5's A.

## 2. Locks

- [ ] 2.1 Add `mix gatehouse.openspec.locks` with `--json`, deriving shape locks from `modified` and `removed` resources; verify `verification/FR-1025/S1`; oracle: taking a shape lock for `added` resources prints a lock on S1's `App.Stock.Lot`.

- [ ] 2.2 Write the tests for `verification/FR-1032/S1` to `S3` first, then read `writes:` from the contract and print write locks and conflicts; verify S1 to S3, and that RESHER's `test/gates/exclusive_test.exs` drops 33, 47, 48 and 93 from its written-by-hand list once their contracts list `writes:`; oracle: treating two write locks as exclusive fails S3, and ignoring `depends_on` fails S2.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate infer-dependencies-from-contracts --strict`.
