## ADDED Requirements

### Requirement: `coding-loop/FR-933` - a plan landing reaches the mirror as a code landing does

Under `loop: [push: true]` with a base of `main`, a plan run that lands
its plan SHALL push the merged `main` to the mirror by the same path and
lease a code landing uses, and its `plan_landed` event SHALL record
`pushed`. Without `push: true` the plan SHALL land on the local base only.

#### Scenario: under push the plan reaches the mirror {#coding-loop/FR-933/S1}
- **GIVEN** a loop clone of a mirror under `push: true` and an approved change without a plan under `plan_approval: :auto`
- **WHEN** its plan run converges and lands
- **THEN** the mirror's `main` and the clone's `main` are the landing's merge and `plan_landed` records `pushed: true`

#### Scenario: without push the plan lands locally {#coding-loop/FR-933/S2}
- **GIVEN** the same clone without `push: true`
- **WHEN** its plan run converges and lands
- **THEN** the clone's `main` is the landing's merge, the mirror's `main` is unchanged and `plan_landed` records `pushed: false`
