## ADDED Requirements

### Requirement: `platform/FR-276` — the web kit ships the UI method

`lagrange_web_kit` SHALL ship a `ui-method` skill at `usage-rules/skills/ui-method/SKILL.md`, in its package files, which a product syncs with `package_skills: [:lagrange_web_kit]`. The skill SHALL give the order of work, rank to treatment, space by context, the colour and accent budget, shape and depth, action priority, states, interaction and access, the look checklist and the kit-first ladder in roles, and SHALL send the reader to `mix gatehouse.kit` and `mix usage_rules.docs` for the product's own names.

#### Scenario: the skill ships {#platform/FR-276/S1}
- **GIVEN** the package
- **WHEN** its files are read
- **THEN** the skill's frontmatter names `ui-method` and the package files include `usage-rules`

#### Scenario: roles, not a product's tokens {#platform/FR-276/S2}
- **GIVEN** the skill
- **WHEN** it is read
- **THEN** it names `mix gatehouse.kit` and `mix usage_rules.docs`, and no product or product token
