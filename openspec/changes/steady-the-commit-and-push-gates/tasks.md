## 1. Product module loading

- [ ] 1.1 Load the product module before reading its DSL in `Lagrange.Config`; verify `verification/FR-1164/S1` by purging the module in a test and reading an option; oracle: without the load, the test raises "is not a Spark DSL module".
  Open: the oracle does not hold. The test passes on main, because Spark's `get_opt` autoloads through `product.fetch_opt/2`, so the load was not kept (design D1, Finding).
- [x] 1.3 Put only the project's apps and dependencies on the code path in `Gatehouse.SourceRules.Telemetry`; verify `verification/FR-1164/S2`; oracle: with every `_build/<env>/lib/*/ebin` prepended, a removed app's older `Axonn.Product` shadowed the real one and `source_rules`, `axonn.observability.check` and `lint.examples` failed with "is not a Spark DSL module" (design D1, Cause).
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/telemetry.ex -- `live?(ebin),` became `true,`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/project_rules_test.exs -- "a module only a removed app's build directory holds is not loaded"
- [ ] 1.2 In Axonn on the new pin, run `mix precommit` cold, without the preload workaround; verify that `source_rules`, `lint.examples` and `axonn.observability.check` pass.

## 2. Index

- [ ] 2.1 Reproduce the emptied index with a staged change and a failing step, and record in design D2 which step writes it.
  Open: not reproduced inside Lagrange's code. What was tried is in design D2, Finding.
- [ ] 2.2 Make that step write a copy of the index; verify `verification/FR-1165/S1`; oracle: on main, the reproduction from 2.1 empties the index.

## 3. Push retry

- [x] 3.1 Retry a non-fast-forward push after a green prepush, up to three attempts; verify `verification/FR-1166/S1` and `S2` with a bare remote that moves during prepush; oracle: without the retry, S1 ends in a rejected push.
  Fault-injection: packages/gatehouse/lib/gatehouse/push.ex -- `with :moved <- moved(root, remote, branch, out),` became `with :moved <- {:error, out},`
  Caught-by: packages/gatehouse/test/gatehouse/push_retry_test.exs -- "a push whose main moved during the gate is rebased, gated again and lands"
  Fault-injection: packages/gatehouse/lib/gatehouse/push.ex -- the `git(root, ["rebase", "--abort"])` line was deleted
  Caught-by: packages/gatehouse/test/gatehouse/push_retry_test.exs -- "a rebase that conflicts is aborted, the branch kept and the files named"

## 4. Gates

- [ ] 4.1 `mix precommit` and the `lagrange_resource` and `gatehouse` suites green.
