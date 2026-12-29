## ADDED Requirements

### Requirement: `coding-loop/FR-2018` - only the runner's own prepush holds the grant

`Lagrange.Loop.Gate.check/4` SHALL run a `prepush` with
`GATEHOUSE_PREPUSH_BY` set: `loop-verdict` for the runner's finish grade,
`loop-train` otherwise (staging). Every agent turn the loop starts (coder,
planner, reviewer) SHALL run with `GATEHOUSE_PREPUSH_BY` unset, whatever the
runner's own environment holds, so an agent turn's prepush is refused.

#### Scenario: a coder turn's prepush is refused {#coding-loop/FR-2018/S1}
- **GIVEN** a runner whose own environment holds `GATEHOUSE_PREPUSH_BY=loop-train`
- **WHEN** it starts a coder turn
- **THEN** the turn's environment unsets `GATEHOUSE_PREPUSH_BY` and holds `GATEHOUSE_ACTOR=agent`, so its `mix prepush` exits 77

#### Scenario: the train's prepush is granted {#coding-loop/FR-2018/S2}
- **GIVEN** a staging train grading its head
- **WHEN** `Lagrange.Loop.Gate.check/4` runs `prepush`
- **THEN** the command's environment holds `GATEHOUSE_PREPUSH_BY=loop-train`, and the finish grade's holds `loop-verdict`
