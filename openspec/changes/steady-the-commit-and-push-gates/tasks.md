## 1. Product module loading

- [ ] 1.1 Load the product module before reading its DSL in `Lagrange.Config`; verify `verification/FR-1164/S1` by purging the module in a test and reading an option; oracle: without the load, the test raises "is not a Spark DSL module".
- [ ] 1.2 In Axonn on the new pin, run `mix precommit` cold, without the preload workaround; verify that `source_rules`, `lint.examples` and `axonn.observability.check` pass.

## 2. Index

- [ ] 2.1 Reproduce the emptied index with a staged change and a failing step, and record in design D2 which step writes it.
- [ ] 2.2 Make that step write a copy of the index; verify `verification/FR-1165/S1`; oracle: on main, the reproduction from 2.1 empties the index.

## 3. Push retry

- [ ] 3.1 Retry a non-fast-forward push after a green prepush, up to three attempts; verify `verification/FR-1166/S1` and `S2` with a bare remote that moves during prepush; oracle: without the retry, S1 ends in a rejected push.

## 4. Gates

- [ ] 4.1 `mix precommit` and the `lagrange_resource` and `gatehouse` suites green.
