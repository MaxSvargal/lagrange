## Context

`Generated.values/3` builds the base of each action from a fixed draw plus the references the kit seeds (`given`). `Given.seed_given/4` seeds those rows and `Derive` builds the derived examples from the base. RESHER's inventory domain hit three cells this cannot build (proposal, Why).

## Evidence

- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex:315` (`parents/2` on `dev1/main` `f600848d99`): every `belongs_to` whose attribute is in the action's fields, `allow_nil?` ignored.
- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generator.ex:184` (`unique/2`): `value when is_binary(value)` suffixes uuids too.
- RESHER `resher@0327ec187:test/resher/inventory/derived_test.exs:16-22` and `:406-445`: the skips and written cells.
- `mix test test/lagrange/examples/derived_inputs_test.exs` on the base: 4 tests, 4 failures; with the change: 4 passed, and `mix test test/lagrange/examples` 94 passed.

## Goals / Non-Goals

Goals: the three cells build a base that passes on a sound resource. Non-Goals: see the proposal.

## Decisions

- **D1. A version is built, not drawn.** For an update action with an argument named `version_id` on a resource with a `has_many` whose destination attribute is `version_source_id`, `given` gains `version: {:version, :row}`. `Given.seed_given/4` updates the seeded row once through its first update action (primary first) that needs no argument and accepts a free string attribute, under the member scope, then reads the row's versions and binds the first; the input names `{:given, :version, <primary key>}`. The kit raises if no such update exists or the update wrote no version, so a product sees why the cell cannot build. Alternative rejected: writing a version row directly, which would skip the product's own versioning and could pass a version the product never writes.
- **D2. A reference is seeded only when required.** An accepted attribute or argument is required when the action lists it in `require_attributes`, or, on a create, when it is `allow_nil?: false` with no default and not in `allow_nil_input`; an argument when it is `allow_nil?: false`. An optional reference is dropped from the draw too, so the base does not name a random id. Derived examples that set a reference still set it themselves.
- **D3. Only string identity values get the suffix.** `unique/2` checks the attribute type (`Ash.Type.String`, `Ash.Type.CiString`); a uuid, a number or a tenant key stays as drawn. A uuid identity value is already unique by draw or by reference to a seeded row.

## Risks / Trade-offs

- [A product whose base relied on the seeded optional parent now runs without it] -> its base reports the failure with the action named; a written example or `skip:` restores the old cell.
- [The update that writes the version may itself be refused on some products] -> the kit raises naming the resource; a skip with a reason takes the cell out.
