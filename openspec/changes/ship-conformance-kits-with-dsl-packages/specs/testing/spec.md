## ADDED Requirements

Reason (`testing/FR-931`): the transitions kit sits in `test/support`, so
a product has no documented way to reach it.

### Requirement: `testing/FR-1012` — the transitions kit ships with `lagrange_resource`

The transitions kit, `Lagrange.Resource.Test.Transitions`, SHALL ship in
`lagrange_resource`'s `test_kit/` (`testing/FR-928`), reach a product's
test build, and stay out of its release. `use
Lagrange.Resource.Test.Transitions` SHALL derive the same tests it
derives today.

#### Scenario: a product reaches the transitions kit {#testing/FR-1012/S1}
- **GIVEN** a product depending on `lagrange_resource` as `testing/FR-928` prescribes, with a test that uses the transitions kit over a guarded resource
- **WHEN** the product's tests run and its release is built
- **THEN** the derived race runs, and the release holds no kit module
