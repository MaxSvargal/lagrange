## ADDED Requirements

### Requirement: `engine/FR-554` — a run records the person it acts for and reloads them for each step

Admission SHALL store on the run a reference to the actor of the caller's
scope, as the actor's resource and primary key, or `:platform` when the
caller passes `actor: :platform`. Each
step SHALL build its scope from the stored tenant and the actor reloaded
from that reference. When the actor no longer loads, the step SHALL fail
with the reason `:actor_unavailable` and SHALL NOT run its executor. A run
admitted with no stored reference SHALL keep a `nil` actor.

#### Scenario: a step acts as the person who started the run {#engine/FR-554/S1}
- **GIVEN** a cashier starts a flow from a screen
- **WHEN** its second step runs on another node after a restart
- **THEN** the step's scope carries the cashier, reloaded from the run's reference

#### Scenario: a removed person stops the run, not a stranger {#engine/FR-554/S2}
- **GIVEN** a run admitted for a person who is then removed from the company
- **WHEN** the next step is due
- **THEN** it fails with `:actor_unavailable` and its executor does not run

### Requirement: `engine/FR-555` — actions and tools a run calls are decided by that person's policies

The `{:action, resource, action}` executor and every MCP tool a run's model
calls SHALL run with the scope built in `engine/FR-554`, so the product's
Ash policies decide with that actor. A forbidden action SHALL fail the step
with the policy error and SHALL write nothing. Each step record SHALL carry
the actor reference and, for an action step, the resource and action it
ran, and `Lagrange.Engine.Flow.status/2` SHALL return them.

#### Scenario: a flow cannot do what the person cannot {#engine/FR-555/S1}
- **GIVEN** a policy that lets only a manager approve a payment
- **WHEN** a cashier's run reaches a step running the payment's `:approve` action
- **THEN** the step fails with the policy error and the payment stays unapproved

#### Scenario: the step shows who acted {#engine/FR-555/S2}
- **WHEN** a manager's run approves the payment
- **THEN** `Flow.status/2` names the manager and `Payment.approve` on that step
