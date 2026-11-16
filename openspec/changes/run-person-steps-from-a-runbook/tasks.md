## 1. The runner

- [ ] 1.1 Write `coding-loop/FR-472/S1` to `S3` first in `packages/gatehouse/test/gatehouse/person_runbook_test.exs` with a temporary repository and a bare remote; all red on the base, which has no command. Then add `mix gatehouse.person` and its reader (design D1 to D4). Verify S1 to S3. Oracle: a runner that ignores a failed `check` pushes in S1; a commit message built without the blank-line grouping fails S3.

## 2. The skill

- [ ] 2.1 After 1.1, change the orchestrator skill to name `mix gatehouse.person` for person steps. Verify `mix gatehouse.openspec.check` passes its prompt-names check. {no-behavior: text only}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate run-person-steps-from-a-runbook --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
