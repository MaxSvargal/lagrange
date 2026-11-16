## 1. The task brief

- [ ] 1.1 Write `testing/FR-1287/S1` and `S4` first in `packages/gatehouse/test/gatehouse/brief_task_test.exs`, with a fixture change built in the test's tmp dir the way `brief_change_test.exs` builds one (two tasks, two requirements, D1 and D2, two contract resources, one file under a declared context); red while `--task` is not an option. Then add `Gatehouse.Brief.Task` in `packages/gatehouse/lib/gatehouse/brief/task.ex` by design D1, D2 and D4 (task line reader, citations in first-mention order, design and contract slices, `Brief.gates/3` on the named paths, read-only and commit sections), the `--task` option and usage line in `Gatehouse.Brief.main/3`, and make `Gatehouse.Readonly`'s globs and `Brief`'s spec reader public. Verify S1, S4 and the existing `brief_change_test.exs` and `brief_test.exs`. Fault-injection plan: print every scenario of a requirement cited by scenario; S1 fails on the second requirement's other scenarios. Second: match a resource by any last segment; S1 fails when the fixture's two resources share one. Oracle: a brief that prints the whole design passes S1's D2 check and fails its "no D1" check. {tokens: 40000}
- [ ] 1.2 Write `testing/FR-1287/S2` and `S3` first in `brief_task_test.exs`; red while the living spec is read first and unresolved ids are dropped. Then read the delta before the living spec by design D3, and add the `Unresolved` section with bare-id candidates by design D2. Verify S2 and S3. Fault-injection plan: read the living spec first; S2 fails on the delta's text. Second: resolve a bare id to the first capability found; S3 fails on the ambiguous id. Oracle: an unresolved list that exits 1 passes S3's listing and fails its exit 0. {tokens: 25000}

## 2. Determinism and locality

- [ ] 2.1 Write `testing/FR-1288/S1` to `S3` in `brief_task_test.exs`, each over the fixture of 1.1, and add the `--json` form of design D4 with keys in fixed order. Verify S1 to S3. Fault-injection plan: render paths with `Path.expand/1`; S1 fails on the absolute path. Second: order resources by the contract's order instead of first mention; S2 still passes and a fixture row in S1 that names the second resource first fails. Oracle: a brief that hashes the whole change into a header passes S1 and fails S2. {tokens: 25000}

## 3. The lane protocol

- [ ] 3.1 Replace the brief sentence of the Budget section in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md` with design D5's paragraph, add its eval case to `evals/evals.json`, and add `--task` to `packages/gatehouse/lib/mix/tasks/gatehouse.brief.ex`'s moduledoc and the package README's command table. Verify `packages/gatehouse_openspec/test/claude_plugin_test.exs` passes (its evals shape check holds the new case) and `mix precommit`'s `package_surface` step passes. {no-behavior: skill text, eval and docs} {tokens: 15000}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate brief-a-lane-from-one-task --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
