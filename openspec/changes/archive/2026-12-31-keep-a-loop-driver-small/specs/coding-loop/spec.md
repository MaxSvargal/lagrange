## MODIFIED Requirements

### Requirement: `coding-loop/FR-1948` - a running loop keeps the code it started with

At its start a loop run SHALL load its own code: every module of the loop's
application and of the applications it depends on, and each module that the
product's `.gatehouse.exs` or the environment of those applications names,
with the modules that one calls by name. It SHALL NOT load the other modules
of the product's build then. A loop run SHALL NOT load a module of its own
code compiled after it started, and a run whose checkout moved under it SHALL
stop at its next safe point with the restart exit rather than fail inside a
landing.

#### Scenario: the checkout is rebuilt under a live run {#coding-loop/FR-1948/S1}
- **WHEN** a run is alive and its checkout is moved and recompiled, adding a module the run's next step calls
- **THEN** the run's next step either runs the code it started with or the run exits with the restart code before the step, and no `UndefinedFunctionError` occurs

#### Scenario: a module that no run calls stays on disk {#coding-loop/FR-1948/S2}
- **GIVEN** a build that holds the loop's applications and one more application, which no configuration names
- **WHEN** a run starts
- **THEN** every module of the loop's application is loaded, and no module of the other application is
