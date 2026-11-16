## ADDED Requirements

### Requirement: `engine/FR-551` — a pipeline declares the run-event kinds its flow records

A pipeline SHALL declare in its `records` option each kind its flow writes
outside a check, and `Lagrange.Engine.RunEvent.kinds/0` SHALL include those
kinds beside the engine's own. An event of a kind that neither the engine
nor a registered pipeline declares SHALL be refused, and the refusal SHALL
name the kind.

#### Scenario: a pipeline's declared kind is accepted {#engine/FR-551/S1}
- **WHEN** a registered pipeline declares `records [:phase_changed]` and its run writes a `:phase_changed` event
- **THEN** the event is stored and `RunEvent.kinds/0` includes `:phase_changed`

#### Scenario: an undeclared kind is refused {#engine/FR-551/S2}
- **WHEN** no registered pipeline declares `:phase_changed`, the engine does not list it, and a run writes one
- **THEN** the write is refused with an error naming `:phase_changed`
