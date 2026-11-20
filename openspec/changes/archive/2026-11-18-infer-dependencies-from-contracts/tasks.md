## 1. Inferred dependencies

- [x] 1.1 Expose reading module refs from any text in `SpecRefs`, parse contracts through `Gatehouse.OpenSpec.Metadata`, collect each open contract's added resources and each open change's uses, resolve against the exact names of `ScenarioLinks.definitions/3`, report a use whose adder is unreachable through `depends_on` and two adders of one module, wire the finding into `mix gatehouse.openspec.status` and `OpenSpec.checks/0`, and add the adder with `--fix` after the cycle check; verify `verification/FR-1022/S1` to `S6`; oracle: checking direct dependencies instead of the closure fails S2, and resolving through `SpecRefs`' segment matcher passes S5's A.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/inferred_dependencies_test.exs` green (8 tests), with `status_test.exs`, `status_agent_test.exs`, `backed_edges_test.exs`, `spec_refs_test.exs`, `checks_test.exs`, `roadmap_test.exs`, `roadmap_chains_test.exs` and `dependency_met_test.exs` (89 tests in all). `SpecRefs.text_refs/1` and `SpecRefs.modules/1` read refs from any text; `Gatehouse.OpenSpec.InferredDependencies` reads contracts through `Metadata.parse/1`, resolves against `DependencyMet.defined/2` (the exact names of `ScenarioLinks.definitions/3`) and reaches through `Roadmap.reachable/2`; it is a check of `OpenSpec.checks/0`, and `mix gatehouse.openspec.status` prints its findings as warnings, fails on them under `GATEHOUSE_ACTOR=agent` (refusal key `status.inferred_dependency`), and with `--fix` adds each adder through `Metadata.put!/3` after the unbacked drop, refusing an edge that closes a cycle with the tree or an edge added before it.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/inferred_dependencies.ex -- the reach test read only the direct `depends_on` instead of the closure
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/inferred_dependencies_test.exs:103 -- "an adder reached through another change is enough"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/inferred_dependencies.ex -- a use counted as defined through `SpecRefs.resolver/2`'s segment matcher
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/inferred_dependencies_test.exs:137 -- "a module defined only as a run of another's segments is not defined"

## 2. Locks

- [x] 2.1 Add `mix gatehouse.openspec.locks` with `--json`, deriving shape locks from `modified` and `removed` resources; verify `verification/FR-1025/S1`; oracle: taking a shape lock for `added` resources prints a lock on S1's `App.Stock.Lot`.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/locks_test.exs` green (2 tests). `Gatehouse.OpenSpec.Locks.build/3` reads each open contract through `InferredDependencies.contract/3`; the task takes change ids, refuses one that names no open change, and prints text or `--json`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/locks.ex -- an `added` resource took a shape lock too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/locks_test.exs:55 -- "a modified resource takes a shape lock, an added one none"

- [x] 2.2 Write the tests for `verification/FR-1032/S1` to `S3` first, then read `writes:` from the contract and print write locks and conflicts; verify S1 to S3, and that RESHER's `test/gates/exclusive_test.exs` drops 33, 47, 48 and 93 from its written-by-hand list once their contracts list `writes:`; oracle: treating two write locks as exclusive fails S3, and ignoring `depends_on` fails S2.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/locks_test.exs` green (5 tests; S1 to S3 were red before the code). `Locks.build/3` reads `writes:` entries (`module:`, `reason:`) as `:write` locks and returns `conflicts:`, each a shape and a write lock on one resource whose changes neither reaches the other through `Roadmap.reachable/2`; text output adds `conflict  A  B  Resource` rows. The RESHER half waits on RESHER's person-owned contracts of 33, 47, 48 and 93 listing `writes:`; until then its hand-set list stays as it is.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/locks.ex -- any lock kind paired with a write lock, so two write locks conflict
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/locks_test.exs:117 -- "two writers share"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/locks.ex -- the `depends_on` order check dropped from the conflict
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/locks_test.exs:109 -- "ordered changes do not conflict"

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate infer-dependencies-from-contracts --strict`.
  Verify: `mix precommit` exit 0 on the tree of 2.2; `openspec validate infer-dependencies-from-contracts --strict` prints "is valid".
