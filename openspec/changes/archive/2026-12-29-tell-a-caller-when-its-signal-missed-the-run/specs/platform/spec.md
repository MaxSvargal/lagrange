## ADDED Requirements

### Requirement: `platform/FR-141` - an upgrade that retargets a call names each call site and its new answers

An upgrade step that rewrites calls of one function into calls of
another SHALL print one notice per rewritten call. The notice SHALL name
the file and line and the answers the new function gives that the old
one did not, as the step states them. A step that rewrote no call SHALL
print nothing.

#### Scenario: two call sites {#platform/FR-141/S1}
- **GIVEN** a product whose two files call `Lagrange.Engine.signal/4`
- **WHEN** the upgrade step `2917ace1` runs
- **THEN** both calls name `Lagrange.Engine.Port.AgentRuns.signal/4`, and the upgrade prints two notices, each naming its file and line and `{:error, %Refused{reason: :run_finished}}`

#### Scenario: nothing to retarget {#platform/FR-141/S2}
- **GIVEN** a product with no call of `Lagrange.Engine.signal/4`
- **WHEN** the upgrade step `2917ace1` runs
- **THEN** no file changes and no notice names the step
