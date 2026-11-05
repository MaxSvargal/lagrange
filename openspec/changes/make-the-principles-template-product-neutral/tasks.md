## 1. Template

- [ ] 1.1 (attended) Apply `patches/template-principles.patch` (design D3): the template's lines 44, 427, 458 and 469 name the product's own gates (design D1), and `test/gatehouse/open_spec/principles_template_test.exs` verifies `platform/FR-215/S1` and `S2`; oracle: the current template fails both scenarios (it names pawl and `mix openspec.ash.sync`).

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate make-the-principles-template-product-neutral --strict`, and confirm `mix gatehouse.prompt_names` reports nothing in the template.
