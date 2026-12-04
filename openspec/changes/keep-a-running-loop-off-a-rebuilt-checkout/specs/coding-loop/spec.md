## ADDED Requirements

### Requirement: `coding-loop/FR-1948` - a running loop keeps the code it started with

A loop run SHALL NOT load a module compiled after it started, and a run
whose checkout moved under it SHALL stop at its next safe point with the
restart exit rather than fail inside a landing.

#### Scenario: the checkout is rebuilt under a live run {#coding-loop/FR-1948/S1}
- **WHEN** a run is alive and its checkout is moved and recompiled, adding a module the run's next step calls
- **THEN** the run's next step either runs the code it started with or the run exits with the restart code before the step, and no `UndefinedFunctionError` occurs
