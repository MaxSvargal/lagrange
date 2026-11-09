## ADDED Requirements

### Requirement: `platform/FR-120` — PubSub refreshes views and nothing else subscribes to it

A module outside the web app's live views and components SHALL NOT
subscribe to a resource's PubSub topic, outside a shrinking allowance that
names each module with a reason. A check SHALL read the source of every
package and product, report each subscription outside that set with its
line, and fail the precommit gate while a finding is not in the allowance.

#### Scenario: a background writer on PubSub is flagged {#platform/FR-120/S1}
- **WHEN** the check reads a `GenServer` that subscribes to `"documents:" <> tenant_id` and recalculates a balance on each message
- **THEN** it reports the module and line, and the gate fails

#### Scenario: a live view's subscription is not a finding {#platform/FR-120/S2}
- **WHEN** the check reads a live view whose rows fold that topic under `platform/FR-020`
- **THEN** it reports nothing for it

### Requirement: `platform/FR-121` — a durable signal listener runs after commit and takes effect once

A signal listener whose `delivery` is the platform's durable delivery SHALL
be enqueued in the emitting transaction with the signal, its path, the
tenant and a reference to the actor. A rolled-back action SHALL leave no
job, and the listener SHALL NOT run before the commit. After the commit the
listener SHALL run with the emitter's tenant and the reloaded actor,
retried as `platform/FR-021` states for effects. The delivery SHALL record
a receipt keyed by the signal id and the listener in the listener's
transaction and SHALL skip a signal it has a receipt for, so a listener
that writes only to the platform's repo takes effect once per signal even
when its job runs twice. Tests SHALL capture the job as `platform/FR-022`
states.

#### Scenario: a rolled-back posting triggers no recalculation {#platform/FR-121/S1}
- **GIVEN** a listener `recalculate` on `:document_posted` with the durable delivery
- **WHEN** a posting emits the signal and its transaction rolls back
- **THEN** no job is recorded and `recalculate` never runs

#### Scenario: a repeated job takes effect once {#platform/FR-121/S2}
- **GIVEN** a posting committed and `recalculate` committed its write for that signal
- **WHEN** the job runs again because the node stopped before the job completed
- **THEN** the delivery finds the receipt, `recalculate` writes nothing, and the job completes

#### Scenario: a failed listener leaves no receipt {#platform/FR-121/S3}
- **WHEN** `recalculate` raises and its transaction rolls back
- **THEN** no receipt is recorded, and the next attempt runs the listener under the same tenant and actor

### Requirement: `platform/FR-122` — each signal listener's commit point is listed and checked

`mix lagrange.signals` SHALL list every signal listener with its emitting
resource, its own domain, its delivery and its commit point: the same
commit for an inline delivery, after commit for the durable delivery. A
listener with the inline delivery whose resource belongs to a domain other
than the emitter's SHALL be reported by the check, which SHALL fail the
precommit gate outside a shrinking allowance.

#### Scenario: an inline listener in another domain is refused {#platform/FR-122/S1}
- **WHEN** a ledger resource in the `Ledgers` domain declares an inline listener on a signal a `Sales` resource emits
- **THEN** the check reports the listener and the two domains, and the gate fails

#### Scenario: the same listener with the durable delivery passes {#platform/FR-122/S2}
- **WHEN** the listener changes to the durable delivery
- **THEN** the check reports nothing and the listing shows it after commit

### Requirement: `platform/FR-126` — an outbox key is unique per tenant

An outbox entry SHALL be unique by its effect, its key and its tenant. Two
tenants that record the same effect with the same key SHALL each get an
entry and a run. A tenant that records the same effect and key twice SHALL
get one entry, as today. A platform entry with no tenant SHALL stay unique
by effect and key.

#### Scenario: two tenants with one key both run {#platform/FR-126/S1}
- **WHEN** tenants A and B each record `send_month_report` with the key `2026-10`
- **THEN** two entries are recorded and the effect runs once for each tenant

#### Scenario: one tenant repeats a key {#platform/FR-126/S2}
- **WHEN** tenant A records `send_month_report` with the key `2026-10` again
- **THEN** the second record answers `:duplicate` and the effect does not run again
