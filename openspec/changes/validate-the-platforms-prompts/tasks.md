## 1. Fenced reader input

- [ ] 1.1 Add the engine's escape function and fence `{{ body }}` and `{{ objective }}` in `reader.progress.md`, `reader.size.md` and `reader.waiting.md` with the data statement (design D1); escape in `Waiting.prompt/2`; re-record the fixtures that pin these texts; verify `engine/FR-596/S1` and `S2`; oracle: fencing without escaping passes S2 and fails S1.
- [ ] 1.2 (attended) Pass the escaped `body` from Axonn's reader.
  Deferred: product repository.

## 2. Platform texts

- [ ] 2.1 Add `mix gatehouse.prompt_names` (design D3); verify `platform/FR-213/S1`, `S2` and `S3`; oracle: skipping every line that holds a product name anywhere passes S3 and lets a real defect through on a mixed line, which S1's fixture includes.
- [ ] 2.2 Reword `schemas/lagrange/schema.yaml` lines 5, 59, 169 and 251 and `templates/contract.yaml` lines 3 and 71 so they name what Lagrange ships (`mix openspec.check`, `mix gatehouse.openspec.*`) and drop the exit codes no Lagrange code returns, or attribute them to the product that ships them; `mix gatehouse.prompt_names` passes on both.
- [ ] 2.3 Decide `LagrangeAi.Knowledge`: delete it (no caller outside its tests) or give it a tenant attribute through Ash; record the decision here.
- [ ] 2.4 Frame and escape passages in `lagrange_ai/priv/templates/chat/chat.ex` `system/2` and `Knowledge.system/2` (design D2), unless 2.3 deletes Knowledge; verify `platform/FR-214/S1` and `S2`; oracle: framing without escaping passes S2 and fails S1.
- [ ] 2.5 After 2.1 and 2.2, add a `prompt_names` step running `mix gatehouse.prompt_names` to `Ops.Gates.checks/0` in `ops/lib/gates.ex`, so `mix precommit` runs it; verify `mix precommit` passes on `main`.
  Reworded 2026-11-05: Lagrange's `.gatehouse.exs` sets `gates: Ops.Gates`, so the precommit list comes from `Ops.Gates.list(:precommit)` and a step entry in the settings file has no effect; no person edit is needed.

## 3. Smaller corrections

- [ ] 3.1 In `lagrange_gen.install.ex` `@agents_md`, list every check the probe and the wiring check report (`role`, `plan`, `not_covered`, `route`, `event`, `csrf`, `required`, `flash`, `seed` are missing) and say "probe" where it says "proof"; a test compares the list with the probe's check names so a new check fails it.
- [ ] 3.2 Remove the triple spaces in `fragment.resume.out_of_room.md` and update `test/fixtures/prompts/moved/fragment.resume.out_of_room.txt` in the same commit.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.prompt_names` and `openspec validate validate-the-platforms-prompts --strict`.
