## 1. Refusals

- [x] 1.1 Write `verification/FR-9134/S1` and `S2` first in `packages/gatehouse/test/gatehouse/refusal_person_path_test.exs`; red on the five texts. Then name the command in `steps.ex` (`text`, `prompt_names`, `test_integrity` fixes) and in `source_rules/test_integrity.ex`'s two findings. Verify the file and the test_integrity tests pass. {tokens: 20000}
  Fault-injection: packages/gatehouse/lib/gatehouse/steps.ex -- the `test_integrity` fix names no command
  Caught-by: packages/gatehouse/test/gatehouse/refusal_person_path_test.exs -- "verification/FR-9134/S1 every person-deferring fix names a command"

## 2. The instruct task

- [x] 2.1 Write `verification/FR-9135/S1` to `S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_instruct_test.exs`. Then add `Mix.Tasks.Gatehouse.Instruct`, committing the index with hooks off as `Gatehouse.HotfixLand` does, refusing an unlisted author as `Gatehouse.Ceilings.raise_ceiling/4` does. Verify the file passes. {tokens: 20000}
  Fault-injection: packages/gatehouse/lib/gatehouse/instruct.ex -- the `persons:` check is dropped
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_instruct_test.exs -- "verification/FR-9135/S3 empty words or an unlisted author are refused"

## 3. The document

- [x] 3.1 Write `verification/FR-9136/S1` first in `packages/gatehouse/test/gatehouse/platform_paths_doc_test.exs`. Then write `docs/agents/platform-paths.md` (approve, instruct, ceiling raise, id_next, worktree add, land) and point the lane protocol and orchestrator skills at it. Verify the file passes and `mix gatehouse.openspec.check` exits 0. {tokens: 10000}
  Fault-injection: docs/agents/platform-paths.md -- a row names `mix gatehouse.nope`
  Caught-by: packages/gatehouse/test/gatehouse/platform_paths_doc_test.exs -- "verification/FR-9136/S1 every named task exists"

## Records

- 1.1: five step and test_integrity fixes and two refusal table rows now
  name a command; S1 was red on six keys first. A `text:` or
  `prompt_names:` allow entry is committed by `mix gatehouse.instruct`,
  whose commit `Gatehouse.Ceilings.by_person/3` reads.
- 2.1: the task commits the index, so the same commit carries a person's
  read-only edit. Fault injection: dropping the `persons:` check failed S3.
- 3.1: S1 looks for the task module under `packages/*/lib/mix/tasks`, since
  `gatehouse` alone cannot load `gatehouse_openspec`'s tasks. Fault
  injection: a `mix gatehouse.nope` row failed S1.
