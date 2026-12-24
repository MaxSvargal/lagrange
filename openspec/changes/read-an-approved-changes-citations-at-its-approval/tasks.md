## 1. The approval tree

- [ ] 1.1 Write `verification/FR-1417/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/citations_test.exs`, over a tmp git repository whose approval is a real commit; S1 is red on the base. Then add the fallback to `Gatehouse.OpenSpec.Citations` (design D1, D2). Verify the file. Fault-injection plan: read the tree of the base's tip instead of the approval commit; S1 fails. Second: read the fallback for a draft too; S3 passes a moved file. Oracle: a fallback that reports everything as a warning passes S1 and fails S2. {tokens: 35000} {tier: standard}

## 2. Pinning

- [ ] 2.1 Write `verification/FR-1418/S1` and `S2` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_citations_test.exs`; red on the base. Then add the task (design D3). Verify the file. Fault-injection plan: rewrite every citation, resolved or not; the variant with an unresolved one fails. Second: skip the status check; S2 writes. Oracle: a task that writes nothing passes S2 and fails S1. {tokens: 30000} {tier: standard}
- [ ] 2.2 Name the command in the `openspec-propose` text of `packages/gatehouse_openspec/priv/claude_plugin` and in `docs/agents/gates.md`. {no-behavior: docs} {tokens: 4000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `openspec validate read-an-approved-changes-citations-at-its-approval --strict`, `mix openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
