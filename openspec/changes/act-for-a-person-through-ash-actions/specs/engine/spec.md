## ADDED Requirements

### Requirement: `engine/FR-554` — a run records the person it acts for and reloads them for each step

Admission SHALL store on the run a reference to the actor of the caller's
scope, as the actor's resource and primary key, or `:platform` when the
caller passes `actor: :platform`. A product configured to require actors
SHALL have a flow admission without either refused naming the flow. Each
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

### Requirement: `engine/FR-556` — a model's write waits for a person

An Ash action of type create, update or destroy that a run exposes to a
model as a tool SHALL NOT run when the model calls it. The call SHALL
become the proposed input of an `ask` on that step, and the action SHALL
run, with the approving person's actor, only after a person approves the
ask and only if that person's policies allow the action. A read action
exposed as a tool SHALL run when called, under `engine/FR-555`. A flow that
exposes a write action to a model without such an ask SHALL fail
compilation naming the flow, the step and the action.

#### Scenario: an assistant drafts, a person posts {#engine/FR-556/S1}
- **GIVEN** a step that lets a model call `Invoice.post`
- **WHEN** the model calls it with a total of 12 500
- **THEN** no invoice is posted and the step opens an ask showing the proposed input

#### Scenario: an approval by a person without the right does not post {#engine/FR-556/S2}
- **WHEN** a person whose policy forbids `Invoice.post` approves that ask
- **THEN** the action is refused, nothing is posted, and the ask stays open

#### Scenario: a read tool runs at once {#engine/FR-556/S3}
- **WHEN** the model calls a read action listing the company's open invoices
- **THEN** it returns the rows the run's actor may read, with no ask
