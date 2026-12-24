## 1. Keys

- [ ] 1.1 After `keep-one-copy-of-the-tooling` moves the grader, add the `keys:` setting mapping a key to a DSL section path, and one reader over `Spark.Dsl.Extension.get_opt/3`, `get_entities/2` and `Spark.extensions/1`; verify `verification/FR-991/S1` and `S2`; oracle: removing the setting turns S1's exit 1 into exit 3.

## 2. Baseline

- [ ] 2.1 Read the baseline from the `contract.md` sidecars at the base ref through git when no `.baseline.json` exists; verify `verification/FR-992/S1`; oracle: a `.baseline.json` present still wins. {tier: standard}

## 3. Gate mode

- [ ] 3.1 Add `--allow-remaining`, and end the gate step `warned` when it printed remaining work; verify `verification/FR-993/S1` and `S2`.
- [ ] 3.2 Run the moved grader over axonn with no new setting; verify its output is unchanged.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate grade-a-products-process-in-gatehouse-openspec --strict`.
