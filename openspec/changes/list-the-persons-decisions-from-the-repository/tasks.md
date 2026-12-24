## 1. Queue

- [x] 1.1 Write `test/gatehouse/open_spec/person_queue_test.exs` for `verification/FR-1065/S1` to `S3` and `verification/FR-1066/S1` to `S3`, then add `Gatehouse.OpenSpec.PersonQueue` and `mix gatehouse.openspec.person` by design D1 to D3. Verify the six scenarios. Oracle: a queue that keeps an SCR after its `Decision:` line, or drops a draft the escalation refuses, fails S2 or S1.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex -- `@decided` set to `~r/\A\z/`, so no SCR is ever answered
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs:114 -- "an SCR with a decision line drops out"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex -- `reasons != []` inverted to `reasons == []` in `approvals/3`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs:51 -- "a critical draft is an approve item naming its reason and command"
- [x] 1.2 Write `verification/FR-1067/S1`, `S2`, `verification/FR-1068/S1` and `S2` in the same file, then add the task, patch, ownership and deadline sources by design D4 and D5. Verify the four scenarios. Oracle: a parser that lets a ticked task's notes close the open task before it loses that task's recommendation, which S1's ticked 1.2 between notes catches.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex -- `open_tasks/1` keeps ticked tasks (`{true, ...}` widened to `{_open, ...}`)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs:147 -- "unticked attended tasks are listed by kind; ticked ones are not"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex -- `tasks/2` never classifies a task as `protected-edit`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs:147 -- "unticked attended tasks are listed by kind; ticked ones are not"

## 2. Anchors

- [ ] 2.1 Run `mix gatehouse.openspec.person` on `main` and write each missing anchor by design D7: `Recommended:` lines in the open SCRs and both patches, notes under the external tasks, eight SCRs, the settings patch and the testing split draft. Verify every item the orchestrator named lists a recommendation. {tier: standard}
  {no-behavior: text anchors only; no code}
- [ ] 2.2 {person: person/001-gatehouse-exs.patch} A person applies `person/001-gatehouse-exs.patch` with `git apply`, in the commit that deletes the Russian catalogues. It closes let-an-agent-rewrite-a-test-under-review 2.2, keep-repository-text-in-english 4.2 and the settings part of ship-russian-translations-as-a-locale-package 3.1. Verify `git apply --check` passes on `main`, and on a copy with the patch applied `MIX_ENV=test mix compile`, `mix gatehouse.openspec.ids` and `mix openspec.check` exit 0. {tier: standard}
  {no-behavior: a settings edit by the person}

## 3. Gates

- [ ] 3.1 Run the package suite, `openspec validate list-the-persons-decisions-from-the-repository --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
