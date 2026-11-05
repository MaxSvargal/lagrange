## 1. Template

- [x] 1.1 (attended) Apply `patches/template-principles.patch` (design D3): the template's lines 44, 427, 458 and 469 name the product's own gates (design D1), and `test/gatehouse/open_spec/principles_template_test.exs` verifies `platform/FR-215/S1` and `S2`; oracle: the current template fails both scenarios (it names pawl and `mix openspec.ash.sync`).
- [ ] 1.2 After 1.1, once every task name the shipped skills give (`mix lagrange.loop`, `mix gatehouse.handback`, `mix gatehouse.openspec.task_commit`) ships with Lagrange or has a person's `prompt_names: [allow:]` entry, make `Ops.Gates`'s `prompt_names` step block instead of report (drop its `run:` override in `ops/lib/gates.ex`), and say so in `ops/test/prompt_names_step_test.exs`; verify `mix precommit` passes; oracle: a shipped prompt naming `mix no.such.task` then fails `mix precommit`.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate make-the-principles-template-product-neutral --strict`, and confirm `mix gatehouse.prompt_names` reports nothing in the template.
