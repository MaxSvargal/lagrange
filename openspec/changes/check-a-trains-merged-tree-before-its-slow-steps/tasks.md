## 1. The check on the merged tree

- [ ] 1.1 Write `coding-loop/FR-896/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_cheap_test.exs`, with real git branches in a tmp repository and step stubs that record the order of their calls; red on the base, where the lander has no such step. Then run the product's `cheap:` list in the lander after the merges (design D1). Verify the file and `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs`. Fault-injection plan: start the rehearsal in the same pass as the check; S1 records a rehearsal. Second: run the list after the approvals; S2's order differs. Oracle: a lander that runs no checks passes S2's first half and fails S1. {tokens: 45000} {tier: standard}

## 2. The lane a red names

- [ ] 2.1 Write `coding-loop/FR-897/S1` to `S3` first in the same file, with entries whose diffs make a fixture check red alone, not at all, and only together; red on the base. Then add the base rerun and the absences (design D2, D3). Verify the file. Fault-injection plan: take the first entry of the train as the culprit; S1 returns the first. Second: skip the base run; S2 returns an entry. Third: return every entry of a red pair; S3 returns both and forms a train of one, instead of holding. Oracle: a lander that holds the whole train passes S3 and fails S1. {tokens: 60000}

## 3. The drivers

- [ ] 3.1 Write `coding-loop/FR-915/S1` first in the same file, on a real clone with no `merge.*` configuration and two branches that each add a row to a `merge=bookkeeping` fixture; red on the base. Then register the drivers before the first merge (design D4). Verify the file. Fault-injection plan: register only `regenerate`; S1 holds an entry. Oracle: a lander that resolves every conflict to one side passes the no-conflict half and loses a row. {tokens: 25000}

## 4. Gates

- [ ] 4.1 Run `openspec validate check-a-trains-merged-tree-before-its-slow-steps --strict`, `mix openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
