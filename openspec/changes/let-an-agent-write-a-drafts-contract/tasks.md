## 1. The predicate and the step

- [ ] 1.1 Write `verification/FR-1342/S1`, `S2`, `S3` and `S5` first in `packages/gatehouse/test/gatehouse/readonly_draft_contract_test.exs` over a fixture repository; red while the step refuses every matching path. Then add `Gatehouse.Readonly.draft_contract?/3` by design D1 and D2, and pass a draft's contract in the step's per-path check by D3. Verify the four scenarios and `readonly_test.exs`. Fault-injection plan: read the working tree's status alone; S3 fails. Oracle: a predicate that matches `contract.yaml` under any directory named `changes` passes S1 to S3 and fails S5. {tokens: 25000}

## 2. The hooks

- [ ] 2.1 Write `testing/FR-1035/S3` and an approved-change case of `testing/FR-1035/S1` first in `packages/gatehouse_openspec/test/claude_plugin/contract_guard_test.exs` over a fixture repository; red while `contract-guard.sh` refuses by the path. Then read the change's status and `HEAD`'s copy in `packages/gatehouse_openspec/priv/claude_plugin/scripts/contract-guard.sh` by design D4, and name the status in the refusal. Verify every test of the file. Fault-injection plan: skip `HEAD`'s copy; a demotion case the test adds passes the write. Oracle: a guard that passes any change holding `.openspec.yaml` passes S3 and fails the approved case. {tokens: 15000}
- [ ] 2.2 Write `verification/FR-1342/S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/protected_paths_draft_test.exs` over a fixture repository with `readonly:`; red while the Bash guard denies both. Then make `Gatehouse.OpenSpec.ProtectedPaths` ask `Gatehouse.Readonly.draft_contract?(root, "HEAD", rel)` before it denies a resolved `:write` target (design D4). Verify S4 and `protected_paths_hook_test.exs`. Fault-injection plan: ask the predicate with a ref the repository does not hold, so the working tree alone decides; a demotion case the test adds passes the write. Oracle: a guard that passes every target named `contract.yaml` passes the draft write and fails the approved one. {tokens: 15000}

## 3. The rule text

- [ ] 3.1 Say "an approved change's `contract.yaml`" where the lane protocol skill (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`), the orchestrator skill, the reviewer skill and its `references/checks.md`, `docs/agents/conventions.md`, `docs/agents/issue-tracker.md` and `docs/agents/skills.md` say any contract is read-only. Verify `grep -rn "any \`contract.yaml\`\|agent CANNOT write" packages/gatehouse_openspec/priv docs/agents` finds nothing. {no-behavior: documentation} {tokens: 8000}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `openspec validate let-an-agent-write-a-drafts-contract --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 8000}
