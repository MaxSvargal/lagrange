## 1. Refusals

- [ ] 1.1 Write `verification/FR-9134/S1` and `S2` first in `packages/gatehouse/test/gatehouse/refusal_person_path_test.exs`; red on the five texts. Then name the command in `steps.ex` (`text`, `prompt_names`, `test_integrity` fixes) and in `source_rules/test_integrity.ex`'s two findings. Verify the file and the test_integrity tests pass. {tokens: 20000}

## 2. The instruct task

- [ ] 2.1 Write `verification/FR-9135/S1` to `S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_instruct_test.exs`. Then add `Mix.Tasks.Gatehouse.Instruct`, committing the index with hooks off as `Gatehouse.HotfixLand` does, refusing an unlisted author as `Gatehouse.Ceilings.raise_ceiling/4` does. Verify the file passes. {tokens: 20000}

## 3. The document

- [ ] 3.1 Write `verification/FR-9136/S1` first in `packages/gatehouse/test/gatehouse/platform_paths_doc_test.exs`. Then write `docs/agents/platform-paths.md` (approve, instruct, ceiling raise, id_next, worktree add, land) and point the lane protocol and orchestrator skills at it. Verify the file passes and `mix gatehouse.openspec.check` exits 0. {tokens: 10000}
