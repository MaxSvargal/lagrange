## 1. Fenced reader input

- [x] 1.1 Add the engine's escape function and fence `{{ body }}` and `{{ objective }}` in `reader.progress.md`, `reader.size.md` and `reader.waiting.md` with the data statement (design D1); escape in `Waiting.prompt/2`; re-record the fixtures that pin these texts; verify `engine/FR-596/S1` and `S2`; oracle: fencing without escaping passes S2 and fails S1.
  Note: the escaping lives in `Fragment.render/4`, not `Waiting.prompt/2`, so every reader is covered, Axonn's included (design D1); no fixture pinned these texts.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/prompt/fragment.ex -- `fence/2` returned the assigns unchanged instead of escaping the fenced one
  Caught-by: packages/lagrange_engine/test/lagrange/engine/waiting_prompt_test.exs -- "an objective that closes its own block stays inside it, escaped"
- [ ] 1.2 {later: adopt-finished-platform-changes-in-the-products} {person: person/001-pass-the-escaped-body-from-axonn.md} Pass the escaped `body` from Axonn's reader.
  Note: the engine escapes when it renders, so Axonn's reader passes `body` as it is; what remains is republishing any published version of `reader.progress` or `reader.size` with the fence.
  Deferred: product repository.

## 2. Platform texts

- [x] 2.1 Add `mix gatehouse.prompt_names` (design D3); verify `platform/FR-213/S1`, `S2` and `S3`; oracle: skipping every line that holds a product name anywhere passes S3 and lets a real defect through on a mixed line, which S1's fixture includes.
  Note: the step is `Gatehouse.Steps.step(:prompt_names)`; wiring it into `.gatehouse.exs` is task 2.5, a person's. On this tree it reports names a person must allow or fix: `openspec/principles.md` (read-only: `openspec.ash.sync`, `mutants.check`, `verify`), the orchestrator skill's spec-first `lagrange.loop` and `gatehouse.handback`, and the dead path in `lagrange_hosting`'s cold-start worker.
  Fault-injection: packages/gatehouse/lib/gatehouse/prompt_names.ex -- the product-line pattern matched a product name anywhere in the line
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_prompt_names_test.exs -- "a task no package defines and the root does not alias fails, named"
- [x] 2.2 Reword `schemas/lagrange/schema.yaml` lines 5, 59, 169 and 251 and `templates/contract.yaml` lines 3 and 71 so they name what Lagrange ships (`mix openspec.check`, `mix gatehouse.openspec.*`) and drop the exit codes no Lagrange code returns, or attribute them to the product that ships them; `mix gatehouse.prompt_names` passes on both.
  Note: both now name `mix openspec.check` for the scenario links and describe the resource keys as input for a product's own resource verifier; no exit code is promised, and the schema's `contract` description changed with them. `mix gatehouse.prompt_names` reports nothing in either file.
- [x] 2.3 Decide `LagrangeAi.Knowledge`: delete it (no caller outside its tests) or give it a tenant attribute through Ash; record the decision here.
  Decision: deleted with its test and its `surface.baseline` rows. No package, template or product calls it outside tests; its raw SQL table has no tenant column. `platform/FR-214/S1` graded it, so SCR-001 proposes moving S1 to the chat. Axonn's `apps/axonn/test/axonn/design/backend/knowledge_search_test.exs` names it and goes with it when Axonn next takes Lagrange.
  Note: the owner confirmed the deletion on 2026-11-05. A product that needs document answers later writes a spec for an Ash resource with a tenant attribute.
- [x] 2.4 Frame and escape passages in `lagrange_ai/priv/templates/chat/chat.ex` `system/2` and `Knowledge.system/2` (design D2), unless 2.3 deletes Knowledge; verify `platform/FR-214/S1` and `S2`; oracle: framing without escaping passes S2 and fails S1.
  Note: the chat's framing and escaping live in `LagrangeAi.Chat.system/2`, which the template calls. SCR-001 was accepted on 2026-11-05: S1 now names the chat's escaping test, and `patches/contract-fr-214-s1.patch` moves the contract's S1 row there for the orchestrator to apply.
  Fault-injection: packages/lagrange_ai/lib/lagrange_ai/chat.ex -- `escape_close/1` returned the passage unchanged
  Caught-by: packages/lagrange_ai/test/lagrange_ai/chat_template_test.exs -- "a passage cannot close the block it sits in"
- [x] 2.5 After 2.1 and 2.2, add a `prompt_names` step running `mix gatehouse.prompt_names` to `Ops.Gates.checks/0` in `ops/lib/gates.ex`, so `mix precommit` runs it; verify `mix precommit` passes on `main`.
  Reworded 2026-11-05: Lagrange's `.gatehouse.exs` sets `gates: Ops.Gates`, so the precommit list comes from `Ops.Gates.list(:precommit)` and a step entry in the settings file has no effect; no person edit is needed.
  Note: the step reports instead of blocking. On `main` it still finds 19 names it cannot fix: 15 task names the shipped skills give for tasks open changes will add (`mix lagrange.loop`, `mix gatehouse.handback`, `mix gatehouse.openspec.task_commit`), and 4 in the principles template, which `make-the-principles-template-product-neutral`'s patch fixes. A blocking step would fail `mix precommit` on them, and only a person adds an allow entry; that change's task 1.2 makes it block. The dead question path in `lagrange_hosting`'s cold-start worker is fixed. `mix precommit` passes.
  Fault-injection: ops/lib/gates.ex -- `prompt_names()` dropped from the precommit steps
  Caught-by: ops/test/prompt_names_step_test.exs -- "mix precommit runs prompt_names, and it reports what it finds without blocking"

## 3. Smaller corrections

- [x] 3.1 In `lagrange_gen.install.ex` `@agents_md`, list every check the probe and the wiring check report (`role`, `plan`, `not_covered`, `route`, `event`, `csrf`, `required`, `flash`, `seed` are missing) and say "probe" where it says "proof"; a test compares the list with the probe's check names so a new check fails it.
  Note: the test reads the check names from `lagrange_app`'s probe and wiring sources, so a check added there fails it until `AGENTS.md` explains it; the wiring checks get their own section.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex -- the `role` line removed from `@agents_md`
  Caught-by: packages/lagrange_gen/test/mix/agents_md_checks_test.exs -- "AGENTS.md explains every check a finding can name"
- [x] 3.2 Remove the triple spaces in `fragment.resume.out_of_room.md` and update `test/fixtures/prompts/moved/fragment.resume.out_of_room.txt` in the same commit.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/fragment.resume.out_of_room.md -- the triple spaces put back
  Caught-by: packages/lagrange_engine/test/lagrange/engine/prompt/shipped_spacing_test.exs -- "no shipped text carries spaces left over from a joined string"

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.prompt_names` and `openspec validate validate-the-platforms-prompts --strict`.
  Blocked: `mix gatehouse.prompt_names` exits non-zero on the 19 names of task 2.5's note, none of them this change's to edit; it passes once `make-the-principles-template-product-neutral`'s patch is applied and the skills' tasks ship or a person allows them. `mix precommit` and `openspec validate --strict` pass (2026-11-05).
