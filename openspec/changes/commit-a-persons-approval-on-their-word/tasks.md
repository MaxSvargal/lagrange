## 1. The step

- [x] 1.1 Write `verification/FR-9128/S1` to `S4` first in `packages/gatehouse/test/gatehouse/readonly_approval_commit_test.exs`; red while the step refuses every approved contract. Then add the approval-commit pass to `Gatehouse.Readonly` and the fix line to `Gatehouse.Steps.step(:readonly)`. Verify the file, `readonly_test.exs` and `readonly_draft_contract_test.exs` pass. {tokens: 20000}
  Fault-injection: `packages/gatehouse/lib/gatehouse/ceilings.ex` -- the author check dropped from `person?/2`, which `Readonly` reaches through `by_person/3` (`verification/FR-9121`).
  Caught-by: `packages/gatehouse/test/gatehouse/readonly_approval_commit_test.exs` -- "verification/FR-9128/S3 a Person who is not the author blocks".

## 2. The rule text

- [x] 2.1 Say in the lane protocol and orchestrator skills and in `docs/agents/conventions.md` that an agent approves in a person's name only on that person's explicit word, through `mix gatehouse.openspec.approve CHANGE --commit`. Verify `mix gatehouse.openspec.check` exits 0. {no-behavior: documentation} {tokens: 5000}
