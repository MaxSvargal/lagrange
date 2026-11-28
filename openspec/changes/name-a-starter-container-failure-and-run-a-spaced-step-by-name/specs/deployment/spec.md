## ADDED Requirements

### Requirement: `deployment/FR-1615` - a step name with spaces is addressable by lagrange-lane-gate step:

`lagrange-lane-gate REPO step:SLUG` and `precommit-step:SLUG` SHALL run the
step whose name equals SLUG, or else the one step whose name equals SLUG with
each `_` read as a space. `gatehouse.step` SHALL resolve a name the same way.
A slug that matches no step, or more than one, SHALL be refused naming the
steps.

#### Scenario: the slug runs the spaced step {#deployment/FR-1615/S1}
- **GIVEN** the gate list of `Ops.Gates`, which holds `packages compile alone`
- **WHEN** `mix gatehouse.step packages_compile_alone` resolves its step
- **THEN** it resolves to `packages compile alone`, and `lagrange-lane-gate lagrange step:packages_compile_alone` passes the entry's name check

#### Scenario: an ambiguous or unknown slug is refused {#deployment/FR-1615/S2}
- **GIVEN** a step list holding `a b` and `a_b`, and none named `c d`
- **WHEN** `mix gatehouse.step` resolves `a_b`, then `c_d`
- **THEN** `a_b` resolves to the step named `a_b` exactly, and `c_d` is refused with a line naming the steps
