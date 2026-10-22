# metering Specification

## Purpose
The authoritative account of what was consumed, what it cost, and on whose
behalf — kept in the platform's public schema so it outlives the tenant it
describes, and isolated by policy rather than by placement. The structure lives
in `Axonn.Metering` and is derived by `mix openspec.ash.sync`; this prose
carries only what the DSL cannot say.

## Requirements

<!-- Deliberately empty. This capability was seeded by
     `seed-every-capability-spec` so that `mix openspec.ash.sync --check`
     grades it, not because a requirement was waiting to be written. Prose here
     carries only what the DSL cannot express; anything restating a declared
     attribute, constraint, identity, action, policy or state is a defect under
     Principle III rather than coverage. Requirements arrive with the changes
     that need them. -->

### Requirement: `metering/FR-001` — a tenant reads its own consumption and no one else's

A tenant scope SHALL be able to read the consumption records referencing it, and
SHALL read no record referencing another tenant.

The isolation already exists and this requirement does not restate it; what is
new is that a builder-facing surface is the first thing to depend on it.
`Axonn.Metering.ConsumptionRecord`'s moduledoc notes that a defect here exposes
every other tenant's spend, which is why the assertion is written as a frozen
test rather than left to the policy being present.

#### Scenario: two tenants, two answers {#metering/FR-001/S1}
- **WHEN** consumption has been recorded for two tenants and one of them reads
  its consumption
- **THEN** only its own records are returned
- **AND** the other tenant's records are absent, not merely unlabelled

### Requirement: `metering/FR-002` — a usage figure states what it counts, and does not state a price

Consumption shown to a builder SHALL name the unit it is counted in and the
period it covers. It SHALL be shown in credits against the plan's included
credits for the period, split into one line for agents and one line for image
generation, with the number of images generated beside the image line. It
MUST NOT be presented as an amount of money: no currency figure appears on it.

The credits shown are the same credits the plan's allowance and overage are
counted in (`billing/FR-004`, `billing/FR-010`), so the region and the invoice
cannot disagree about what was used.

Records for which consumption was funded by a tenant-supplied credential and
records funded by the platform are different facts about who paid; where both
are shown, they MUST be distinguishable, and consumption funded by the tenant's
own credential MUST NOT be shown as drawing on the plan's credits.

#### Scenario: usage is shown {#metering/FR-002/S1}
- **WHEN** a builder opens the usage region
- **THEN** each figure names its unit and the period it covers
- **AND** the region shows credits used of the plan's included credits, with
  an Agents line and an Images line
- **AND** nothing on the region states an amount of money

#### Scenario: who paid is not collapsed {#metering/FR-002/S2}
- **WHEN** consumption funded by the organization's own credential and
  consumption funded by the platform both exist in the period
- **THEN** the region distinguishes them

### Requirement: `metering/FR-006` — the funding and usage vocabulary is defined outside any backend adapter

The terms metering uses to say **on whose behalf** a model call was funded and
**what it consumed** SHALL be defined in `model-access`. A backend adapter
supplies the observation that populates them; it SHALL NOT be the place they are
defined, and metering SHALL NOT reach through an adapter to obtain them.

⚠️ This is prose because the DSL cannot say it. `ConsumptionRecord`'s columns and
their closed sets are declared and generated below; what is *not* declarable is
**where the vocabulary those columns speak comes from**. Before
`move-what-is-not-the-cli-out-of-the-cli`, `Axonn.Metering.Handler` asked a
delegated-CLI adapter what a funding source is and how to read a usage figure — a
domain reaching through a provider adapter for a platform concept. See
`openspec/adr/0004-a-backend-adapter-is-read-not-inhabited.md`.

#### Scenario: attribution and usage terms come from model-access {#metering/FR-006/S1}

- **WHEN** metering attributes a model call to a funding source, or records what
  that call consumed
- **THEN** the vocabulary it uses is defined in `model-access`
- **AND** the delegated-CLI adapter supplies only the observation that populates
  it
- **AND** no metering module names a backend adapter to obtain either term

#### Scenario: the vocabulary resolves with no adapter configured {#metering/FR-006/S2}

- **WHEN** the funding, usage and invocation-identity terms are used with no
  backend adapter configured
- **THEN** they resolve
- **AND** they read no application configuration to do so

#### Scenario: the ledger's closed set is not the observation's vocabulary {#metering/FR-006/S3}

- **WHEN** an observed funding source is written to a consumption record
- **THEN** the caller SHALL map the observation onto the column's declared set
  rather than assume the two sets match
- **AND** an observation the ledger has no column value for SHALL be recorded as
  an accounting gap rather than defaulted to a column value

⚠️ The third scenario exists because the two sets are *deliberately different*
and look interchangeable. The observation vocabulary carries a term for "the
event did not say", which the ledger's column has no value for — a ledger row
asserting a funding source it does not know would be a false record, and the
platform records a gap instead of guessing. Nothing in either declaration says
the other exists, which is exactly why this is prose.

### Requirement: `metering/FR-004` — a consumption record that fails to enqueue leaves a gap

The metering handler already promises that a write it cannot attribute becomes an
`AccountingGap`, never a silent drop. The same rule SHALL apply one layer down: when
enqueueing the durable write itself fails, the failure MUST produce an accounting gap
(or, if even that write fails, a logged error naming the run) — the enqueue result is
never discarded.

#### Scenario: a failed enqueue is visible {#metering/FR-004/S1}

- **WHEN** the background-job insert for a consumption record returns an error
- **THEN** an accounting gap records the run and the reason
- **AND** the handler still does not raise into the instrumented call path

### Requirement: `metering/FR-005` — an unenforced cap is an explicit absence

The one bound on spend SHALL be the run budget (`agents/FR-424`), enforced at
dispatch by reserve and settle (`metering/FR-034`), with the tenant's hard
limit (`metering/FR-036`) as the only refusal of a lift. The platform MUST NOT
carry any other surface implying that spend is bounded. A gating counter or
admission check that no write path consults SHALL NOT exist: a cap that is
structurally unreachable misleads an operator into believing spend is bounded
when it is not. A run that reaches its budget SHALL be shown to stop spending,
by a test that drives calls past it.

#### Scenario: no dormant gating surface remains {#metering/FR-005/S1}

- **WHEN** the metering domain is inspected
- **THEN** no gating counter resource or admission check exists without a write path
  that consults it

#### Scenario: a run at its budget stops spending {#metering/FR-005/S2}

- **WHEN** a run's calls are driven until its budget is reached
- **THEN** no further call is launched until the gate is lifted, and the run's spend is at most its budget plus the overrun of the last call to finish

### Requirement: `metering/FR-003` — the funder is observed, never assumed

`015-FR-024` states this rule about `credential_funding_source/2`'s return value. This
requirement states it about the column: the funding source is read from what the harness
reported about the call it actually made, and there is no default for it.

A consumption record's `funding_source` MUST come from an observation of the invocation
— the harness's own report of which credential it authenticated with. Where no funding
source was established, the write MUST become an `AccountingGap`, never a row defaulted
to `:platform_supplied`. A caller MUST NOT be able to declare its own: billing that the
caller can assert is billing the platform cannot audit.

⚠️ `015-FR-024` describes one function's return value; this one describes the column,
which is where the consequence lands.

#### Scenario: an unestablished funder is a gap, not a default {#metering/FR-003/S1}

- **WHEN** a model call carries attribution but no funding source was established
- **THEN** an accounting gap records the run and the reason
- **AND** no consumption record is written with a defaulted `funding_source`

#### Scenario: the caller cannot declare who pays {#metering/FR-003/S2}

- **WHEN** a caller supplies a funding source alongside a consumption event
- **THEN** the supplied value is not what is recorded
- **AND** the recorded value is the one observed from the invocation, or a gap

### Requirement: `metering/FR-022` — a delegated call refused before it launched records nothing

A delegated model call that the platform refused before any process was
launched SHALL record neither a consumption record nor an accounting gap.
This holds on every path that launches one: an agent stage, a design variant
or a research pass, and a conversation read.

A call is refused before launch when either:

- the driver classifies its reason as a pre-launch refusal; or
- there is no driver configured, or no workspace for the call to run in.

In every other failure the call may have consumed something, and the platform
SHALL account for it, never leaving it unrecorded. A call interrupted after
its process started, with no terminal accounting line, is accounted for as one
of two records:

- when the harness had already reported which credential it ran on, a
  consumption record that carries that funding source and the run and is
  marked as not measurable, with no quantity; and
- when nothing had established a funding source, an accounting gap that names
  the run (`metering/FR-032`).

Neither record states a figure nobody measured, and a call is not recorded as
both.

A refused call SHALL still answer its caller with a refusal the caller can
act on. It SHALL NOT raise into the person's request.

⚠️ This exists because an accounting gap is a statement that consumption
happened and is unknown. Written for a call that never launched, it is false,
and the operator reconciling gaps pursues nothing.

#### Scenario: a design variant refused before launch leaves no gap {#metering/FR-022/S1}

- **WHEN** a design variant's delegated call is refused by the driver with a reason it classifies as pre-launch
- **THEN** no consumption record and no accounting gap exists for that variant's attribution, and the variant ends failed with that reason

#### Scenario: a conversation read with no driver configured is refused, not crashed {#metering/FR-022/S2}

- **WHEN** a conversation message is read and no delegated driver is configured
- **THEN** the reader answers with a refusal, no accounting gap is recorded, and the message handling does not raise

#### Scenario: a call interrupted after launch still leaves a gap {#metering/FR-022/S3}

- **WHEN** a delegated call on any of the three paths is interrupted after its process started, no terminal accounting line arrived, and nothing had established its funding source
- **THEN** an accounting gap names the run, and no consumption record exists for it

#### Scenario: a call interrupted after its funder was named is a record that cannot be measured {#metering/FR-022/S4}

- **WHEN** a delegated call is interrupted after its process started and after the harness reported its credential, and no terminal accounting line arrived
- **THEN** one consumption record exists for its attribution, carrying the funding source and the run, marked as not measurable and with no quantity, and no accounting gap exists for it

### Requirement: `metering/FR-023` — consumption can be totalled per tenant, billing period and funding source

The platform SHALL be able to total a tenant's recorded token consumption over any half-open time range, split by funding source. The total for a range SHALL equal the sum of the records whose recorded time falls in it. A record SHALL fall in exactly one of two adjacent ranges, never both and never neither.

The total SHALL be computed in the database, not by loading records into memory.

#### Scenario: adjacent periods do not double count {#metering/FR-023/S1}

- **WHEN** a consumption record's time equals the boundary between two periods
- **THEN** it is counted in the later period only

#### Scenario: funding sources are separated {#metering/FR-023/S2}

- **WHEN** a tenant has platform-funded and own-credential consumption in one period
- **THEN** the period's totals report them separately

### Requirement: `metering/FR-026` — consumption from a run names the stage and call that spent it

Every consumption record written for a launch that belongs to a run's stage
SHALL carry that stage and call (`plan`, `execute` or `repair`). A record with no stage, such as one written
outside a run or before this rule, SHALL be counted in its run's totals exactly
as before, and SHALL be reported as unattributed in any per-stage figure, never
dropped and never guessed.

Adding the stage SHALL NOT change how a record is identified or deduplicated:
the same unit reported twice is still one record.

#### Scenario: a stage's tokens are its own {#metering/FR-026/S1}

- **WHEN** a run's planner and coder stages each consume tokens
- **THEN** each consumption record names the stage and call that consumed it
- **AND** the run's total is the sum of both, as before

#### Scenario: an older record is unattributed, not lost {#metering/FR-026/S2}

- **WHEN** per-stage figures are read over records that carry no stage
- **THEN** those records appear as unattributed and are still in the run's
  total

### Requirement: `metering/FR-027` — an image call is recorded from the provider's own counts and priced into credits by the platform

Every call to the image provider that the provider answered SHALL be recorded as
consumption attributed to the tenant, the project and, when an agent made it,
the run and stage (`metering/FR-026`). The record SHALL carry the provider's own
token counts, split into input, text and thinking output, and image output.
Its measurement SHALL be `platform_observed`. Its funding SHALL be the
platform's.

Because the provider reports no price, the platform SHALL price the call. The
price is the token counts multiplied by the image model's per-modality prices,
multiplied by the image model's markup, all as they stood when the call was
made. The price SHALL be converted into credits at the platform's stated dollar
value of one credit. The amount and the credits SHALL be stored on the call's
single request row. Token rows carry counts only, as for every other record.

A later change to a price, a markup or the value of a credit SHALL NOT change a
call already recorded.

A call the provider refused before producing anything SHALL be recorded with the
counts it reported, which may be zero. A call that never reached the provider
SHALL record nothing (`metering/FR-022`).

Image consumption SHALL NOT be counted in the agents' token totals. The two are
told apart by backend kind.

#### Scenario: a generation is priced from the provider's counts {#metering/FR-027/S1}

- **GIVEN** an image model priced at $1.50, $7.50 and $30.00 per million input,
  text-output and image-output tokens, with markup 2.0, and one credit worth
  $0.25
- **WHEN** a call reports 400 input, 200 text-output and 1,120 image-output
  tokens
- **THEN** its request row carries $0.0714 and 0.2856 credits

#### Scenario: a repriced model does not reprice the past {#metering/FR-027/S2}

- **WHEN** an operator raises an image model's markup after a call was recorded
- **THEN** that call's amount and credits are unchanged

### Requirement: `metering/FR-028` — an application's model calls are the tenant's metered consumption, bounded per application

An application MUST reach models only through the platform's model gateway,
with a per-project token, and MUST NOT hold a model provider's key. Every call
MUST be recorded as consumption of the project's tenant, with
`source: application`, the project, and whether it was chat or embedding.

Chat tokens MUST count as platform-funded consumption toward the plan's
allowance and overage (`billing/FR-004`). Embedding tokens MUST be recorded
and MUST NOT count toward either.

Each application MUST have a monthly chat token cap the owner can change.
A call that would pass the cap MUST be refused by the gateway before it reaches
a provider. A revoked or unknown token MUST be refused.

#### Scenario: a chat reply is metered to the tenant {#metering/FR-028/S1}

- **WHEN** an application's chat gets a reply of 300 output tokens for 1200
  input tokens
- **THEN** one consumption record of 1500 tokens names the tenant, the project
  and `chat`, and counts toward the allowance

#### Scenario: the cap is enforced at the gateway {#metering/FR-028/S2}

- **WHEN** an application at its monthly cap sends a chat request with a
  valid token
- **THEN** the gateway refuses it with the cap reason, and no provider call is
  made

### Requirement: `metering/FR-029` — de-identification reaches every record, including one written before the per-call price rule

De-identifying a tenant's consumption records SHALL rewrite every one of them, and SHALL NOT refuse a record because of a rule that governs how records are written. A per-token record that carries a price, written before price was held on the per-call row alone, SHALL be de-identified like any other, with its amounts unchanged.

A new per-token record that carries a price SHALL still be refused when it is written.

#### Scenario: a priced legacy per-token row is de-identified {#metering/FR-029/S1}

- **WHEN** a tenant that holds a per-token record with an amount and a currency is finalized
- **THEN** every record of the tenant is de-identified, and that record's amount and currency are as they were

#### Scenario: a new priced per-token row is still refused {#metering/FR-029/S2}

- **WHEN** a per-token record with an amount is written
- **THEN** the write is refused with the per-call price rule's message

### Requirement: `metering/FR-032` — a gap names the run whose consumption it records as lost

An accounting gap written because a consumption unit could not be written SHALL carry the reference of the run that unit belonged to, on every path that writes one: a unit whose durable write was refused on its last attempt, a unit the queue refused, and a recording that failed while it was being made. A unit that names no run, or a run reference the gap cannot hold, SHALL still produce a gap, without the run.

Consumption that was lost is found by the run that spent it. A gap with no run states that something was lost and cannot be reconciled with anything.

#### Scenario: an exhausted write names its run {#metering/FR-032/S1}

- **WHEN** a unit that carries a run reference is refused by every attempt of its durable write
- **THEN** the gap recorded for it carries that run reference, the tenant and the reason

#### Scenario: a refused enqueue names its run {#metering/FR-032/S2}

- **WHEN** the queue refuses a unit that carries a run reference
- **THEN** the gap recorded for it carries that run reference

#### Scenario: a recording that failed names its run {#metering/FR-032/S3}

- **WHEN** recording a delegated invocation raises for a call that carries a run reference
- **THEN** the gap recorded for it carries that run reference and the tenant

### Requirement: `metering/FR-031` — a metering write for an offboarded tenant is stored de-identified

Once a tenant has been offboarded, every metering record written for it SHALL be stored under the tenant's surrogate, never under its own id. This holds for a consumption unit and for an accounting gap alike, and for a write that was queued before the offboarding finished and carried out after it. A consumption record stored this way SHALL be marked de-identified.

The write SHALL be kept, not refused: the consumption happened, and its record stays resolvable to the surrogate. A replay of the same unit SHALL collapse into the one stored row. A record for a tenant that was not offboarded SHALL be stored unchanged.

A record that reached the ledger under the tenant's own id while its offboarding was committing SHALL be rewritten to the surrogate once the offboarding has committed.

De-identification is a property of the ledger from the moment of offboarding, not a sweep that ran once.

#### Scenario: a unit written after offboarding is stored under the surrogate {#metering/FR-031/S1}

- **WHEN** a consumption unit queued for a tenant before its offboarding finished is written after it finished
- **THEN** the stored record carries the tenant's surrogate, is marked de-identified, and keeps its quantity
- **AND** no record carries the tenant's own id

#### Scenario: a gap recorded after offboarding carries the surrogate {#metering/FR-031/S2}

- **WHEN** an accounting gap is recorded for an offboarded tenant after its offboarding finished
- **THEN** the gap carries the surrogate and no gap carries the tenant's own id

#### Scenario: a tenant that was not offboarded is untouched {#metering/FR-031/S3}

- **WHEN** a consumption unit is written for a tenant that has not been offboarded
- **THEN** the stored record carries the tenant's own reference and is not marked de-identified

#### Scenario: a replay of a late unit is one record {#metering/FR-031/S4}

- **WHEN** the same late unit is written twice
- **THEN** one record is stored for it, under the surrogate

#### Scenario: a record that landed during offboarding is rewritten when it commits {#metering/FR-031/S5}

- **WHEN** a record carrying the tenant's own id is stored after the offboarding's first rewrite and before it commits
- **THEN** once the offboarding has committed the record carries the surrogate and is marked de-identified

### Requirement: `metering/FR-030` — a run on a credential the platform injected is attributed to the party it was injected for

A delegated run on a credential the platform put into its launch SHALL be recorded as funded by the party that credential was injected for (`metering/FR-003`), whichever string the harness uses to name the credential it authenticated with. The harness's own report names the credential's channel and the platform's launch names what it supplied; the funder is established from both, never from the report alone.

A run the harness reports as using no key, in a launch that carried none of the platform's credentials, SHALL still be recorded as supplied by a subscription.

A funder that neither observation establishes remains an accounting gap and is never defaulted (`metering/FR-003`).

⚠️ The harness reports `none` both for a host logged in by subscription and for a run on an OAuth token the platform supplied. Reading `none` as subscription alone recorded all of the platform's production spend as a subscription's, and no total that bills or reports platform spend saw it.

#### Scenario: a run on the platform's OAuth token is platform spend {#metering/FR-030/S1}

- **WHEN** a delegated run whose launch carried the platform's OAuth token ends with the harness reporting no key
- **THEN** its consumption is recorded as platform-supplied and the tenant's platform-funded token total includes it

#### Scenario: a run with no credential injected stays a subscription run {#metering/FR-030/S2}

- **WHEN** a delegated run whose launch carried no platform credential ends with the harness reporting no key
- **THEN** its consumption is recorded as subscription-supplied and the platform-funded token total does not include it

#### Scenario: the injected credential is attributed to the party it was injected for {#metering/FR-030/S3}

- **WHEN** the platform is configured to inject its credential on a tenant's behalf and a run on that credential ends
- **THEN** its consumption is recorded as tenant-supplied and not as platform-funded

### Requirement: `metering/FR-033` — a turn the platform interrupted for an ended run is that run's spend, recorded as the harness accounted for it

A delegated turn that the platform interrupted because its run reached a terminal state (a cancelled run, a failed run, a deleted thread) SHALL be recorded the way an interrupted turn of a live run is (`metering/FR-022`, `model-access/FR-026`):

- when the harness wrote its terminal event, a consumption record from that event, with the funding source and the run, and no accounting gap;
- when the harness reported its credential and wrote no terminal event, one consumption record marked as not measurable, with no quantity, and no gap;
- when nothing had established a funding source, an accounting gap that names the run (`metering/FR-032`).

A turn that completed on its own after its run reached a terminal state is not billed: it SHALL be recorded as one accounting gap that names the run and carries the harness's identity, as before.

Why: the interrupt is how the platform ends the turn on the run's behalf, and the harness's terminal event is the only measurement there is. Writing a gap with no figure for it loses a number the harness gave, and a gap names nothing the operator can settle without reading the harness's own line.

#### Scenario: an interrupted turn of an ended run is recorded with its usage {#metering/FR-033/S1}

- **WHEN** a run has reached a terminal state and a turn the platform interrupted for it ends with the harness's terminal event carrying usage
- **THEN** the turn's consumption is recorded from that event, attributed to the run and its funding source
- **AND** no accounting gap is written for it

#### Scenario: an interrupted turn of an ended run with no terminal event is a row that cannot be measured {#metering/FR-033/S2}

- **WHEN** a run has reached a terminal state and a turn interrupted for it ends with no terminal event, after the harness reported its credential
- **THEN** one consumption record exists for it, marked as not measurable and with no quantity, and no accounting gap exists for it

#### Scenario: a turn that completed after its run ended is a gap {#metering/FR-033/S3}

- **WHEN** a run has reached a terminal state and a turn attributed to it completes on its own
- **THEN** no consumption record is written for it and one accounting gap names the run with the reason `terminal_run_attribution`

### Requirement: `metering/FR-034` — reserve, then settle; calls in parallel cannot together pass a run's budget

A run's reservation SHALL be taken in one atomic update of the run that
succeeds only when the run's reserved amount, plus its settled spend, plus the
new reservation, is at most its budget. Concurrent calls of one run SHALL be
serialised by that update alone, with no lock held across a call. A
reservation that does not fit SHALL be refused, and the refusal SHALL park the
run (`agents/FR-425`).

A reservation SHALL be settled when its call ends: the reserved amount is
released and the call's actual cost is added to the run's spend. A
reservation whose call never reports, because its stage's lease lapsed, SHALL
be settled at its full amount when the lease is reclaimed. A lapsed call is
counted as spent, never released for free.

#### Scenario: parallel lanes cannot together pass the budget {#metering/FR-034/S1}
- **WHEN** four lanes of one run each try to reserve 3 at the same moment against a remaining budget of 10
- **THEN** exactly three reservations succeed and the fourth parks the run
- **AND** the run's reserved amount never exceeds its budget

#### Scenario: settling replaces the reservation with the actual {#metering/FR-034/S2}
- **WHEN** a call reserved at 3 ends having cost 1.20
- **THEN** the run's reserved amount falls by 3 and its spend rises by 1.20

#### Scenario: a lapsed call is counted at its reservation {#metering/FR-034/S3}
- **WHEN** a stage's lease lapses with a reservation of 3 unsettled, and the lease is reclaimed
- **THEN** the run's spend rises by 3 and its reserved amount falls by 3

### Requirement: `metering/FR-035` — a run's spend is computed in the database, and an unmeterable call counts at its estimate

A run's spend SHALL be the larger of the spend its stages settled and the
total of the consumption records naming the run, computed in the database. An
accounting gap, or a consumption record marked unmeterable, for a call of the
run SHALL count at that call's reservation, never at zero.

#### Scenario: the ledger corrects a low settlement {#metering/FR-035/S1}
- **WHEN** a run's stages settled 2.00 and its consumption records total 2.40
- **THEN** the run's spend is 2.40

#### Scenario: an unmeterable call is not free {#metering/FR-035/S2}
- **WHEN** a call reserved at 3 is recorded as unmeterable
- **THEN** it adds 3 to the run's spend

### Requirement: `metering/FR-036` — a tenant's period standing decides the hard limit, and only a plan with no paid overage has one

A tenant's standing for its current period SHALL be its credits used
against the credits it may spend. Those are its plan's included credits
plus the credits left in its unexpired grants (`billing/FR-023`), all read
from metering's period totals and billing's grants. A tenant SHALL be at
its hard limit when its plan bills no overage and its credits used reach
the credits it may spend. A plan that bills overage SHALL have no hard
limit; its runs are bounded by their run budgets alone. A past-due tenant
keeps its paid plan's terms (`billing/FR-006`).

#### Scenario: a free tenant past its allowance is at its hard limit {#metering/FR-036/S1}
- **WHEN** a free tenant with no grants has used 30 of its 30 included credits this period
- **THEN** it is at its hard limit, and its standing names the renewal date

#### Scenario: a paid tenant past its allowance is not {#metering/FR-036/S2}
- **WHEN** a pro tenant has used more credits than its plan includes
- **THEN** it is not at its hard limit

#### Scenario: a grant moves the hard limit {#metering/FR-036/S3}
- **WHEN** a free tenant has used its 30 included credits and holds a grant with 500 credits left
- **THEN** it is not at its hard limit, and its standing shows 500 credits left

### Requirement: `metering/FR-037` — a lift is a recorded spend authorisation

Every lift of a `:budget_reached` gate SHALL be recorded as a spend
authorisation naming the tenant, the run, who or what lifted it (person,
operator, upgrade or renewal), the amount authorised, the reason when one was
given, and when. A spend authorisation SHALL be append-only and SHALL outlive
its tenant, as the consumption it authorises does. A tenant SHALL read only
its own authorisations.

#### Scenario: a person's lift is recorded {#metering/FR-037/S1}
- **WHEN** a person continues a run that reached its budget of 5
- **THEN** one spend authorisation records that person, that run and an amount of 5

#### Scenario: authorisations outlive the tenant {#metering/FR-037/S2}
- **WHEN** a tenant with recorded authorisations is offboarded
- **THEN** its authorisations remain, de-identified as its consumption records are

## Declared contract

Generated from the Ash DSL. Never hand-edited — change the resource and run
`mix openspec.ash.sync`.

<!-- ash-derived:start domain=Axonn.Metering -->

_Generated by `mix openspec.ash.sync` from the Ash DSL. Do not edit._

**Domain:** `Axonn.Metering`

### `Axonn.Metering.AccountingGap`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `occurred_at` | `UtcDatetimeUsec` | no | yes | -- |
| `reason` | `Atom` | no | yes | -- |
| `reason_detail` | `String` | yes | yes | -- |
| `run_ref` | `String` | yes | yes | -- |
| `source` | `String` | yes | yes | -- |
| `source_event_id` | `String` | yes | yes | -- |
| `tenant_ref` | `String` | yes | yes | -- |

#### Actions

- **`record`** (`create`)
  - Writes down consumption that happened and could not be recorded, so an under-recorded account is detectable rather than silent. The caller supplies a reason from the closed set plus whatever attribution survived the failure; `occurred_at` is stamped with the current time only when the caller did not supply one, because the caller knows when the consumption happened and this changeset only knows when the gap was noticed. 
  - change set_attribute(attribute: `:occurred_at`, value: _opaque (function)_, new?: `true`)
  - change `Axonn.Metering.Changes.DeidentifyLateWrite`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`read`** (`read`, primary)
  - The caller's tenant's accounting gaps: one row per unit of consumption that happened and could not be recorded. 
- **`deidentify`** (`update`)
  - Rewrites the tenant reference at offboarding and reaches nothing else. A gap is the metering row most easily forgotten, because it is the record of one not existing — it carries a tenant reference all the same, so it is scrubbed with the rest. 
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`
- validate present(attributes: `[:tenant_ref]`, exactly: `1`) when attribute_does_not_equal(attribute: `:reason`, value: `:unidentifiable_unit`)

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action.type == :read
Then:
  authorize_if: tenant_ref == {:_context, :tenant_id}
  
When:
  action.type in [:create, :update, :destroy]
Then:
  forbid_unless: actor.platform_admin? == true
  authorize_if: always true
```

### `Axonn.Metering.ConsumptionRecord`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `amount` | `Decimal` | yes | yes | -- |
| `backend_kind` | `Atom` | no | yes | -- |
| `backend_ref` | `String` | yes | yes | -- |
| `call` | `String` | yes | yes | -- |
| `credits` | `Decimal` | yes | yes | -- |
| `currency` | `String` | yes | yes | -- |
| `funding_source` | `Atom` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `key_origin` | `Atom` | no | yes | -- |
| `measurement` | `Atom` | no | yes | -- |
| `measurement_detail` | `String` | yes | yes | -- |
| `model_ref` | `String` | yes | yes | -- |
| `occurred_at` | `UtcDatetimeUsec` | no | yes | -- |
| `period_end` | `UtcDatetimeUsec` | yes | yes | -- |
| `period_start` | `UtcDatetimeUsec` | yes | yes | -- |
| `project_ref` | `String` | yes | yes | -- |
| `prompt_version` | `String` | yes | yes | -- |
| `quantity` | `Decimal` | yes | yes | -- |
| `run_ref` | `String` | yes | yes | -- |
| `source` | `String` | no | yes | -- |
| `source_event_id` | `String` | no | yes | -- |
| `stage_ref` | `String` | yes | yes | -- |
| `tenant_deidentified` | `Boolean` | no | yes | `false` |
| `tenant_ref` | `String` | no | yes | -- |
| `unit` | `Atom` | no | yes | -- |

#### Identities

- `unique_consumption_unit`: `source`, `source_event_id`

#### Actions

- **`period_totals`** (`action`) -- **escape hatch:** generic (`Axonn.Metering.Actions.PeriodTotals`)
  - One tenant's token consumption over the half-open `[from, to)`, summed per funding source in one query (`metering/FR-023`). 
  - arg `from`: `UtcDatetimeUsec`, nullable no
  - arg `tenant_ref`: `String`, nullable no
  - arg `to`: `UtcDatetimeUsec`, nullable no
- **`record`** (`create`)
  - Records one unit of consumption, idempotently. A re-report of the same unit collapses onto the stored row rather than duplicating it or raising, and the caller learns which happened from the write's upsert metadata. A re-report arriving outside the stated deduplication window is a third, distinguishable outcome that leaves the stored quantity alone — the window is measured against the platform's own `inserted_at`, never the caller-supplied `occurred_at`, which a backdated report could otherwise walk past. 
  - change set_attribute(attribute: `:occurred_at`, value: _opaque (function)_, new?: `true`)
  - change `Axonn.Metering.Changes.DeidentifyLateWrite`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`read`** (`read`, primary)
  - The caller's tenant's consumption: what was used, how much of it, and what it cost. 
- **`deidentify`** (`update`)
  - Rewrites the tenant reference and marks the row de-identified at offboarding. It is the only update this resource has and it can reach exactly those two columns, neither of them financial: what was consumed stays unrevisable after the fact. 
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`
- validate present(attributes: `[:quantity]`, exactly: `1`) when attribute_does_not_equal(attribute: `:measurement`, value: `:unmeterable`)
- validate present(attributes: `[:quantity]`, exactly: `0`) when attribute_equals(attribute: `:measurement`, value: `:unmeterable`)
- validate present(attributes: `[:amount, :currency, :credits]`, exactly: `0`) when one_of(attribute: `:unit`, values: `[:embedding_tokens, :input_tokens, :output_tokens, :cached_input_tokens, :cache_creation_tokens, :reasoning_tokens, :image_output_tokens]`)

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action.type == :read
Then:
  authorize_if: tenant_ref == {:_context, :tenant_id}
  
When:
  action == :period_totals
Then:
  authorize_if: the totalled tenant is the caller's tenant
  
When:
  action.type in [:create, :update, :destroy]
Then:
  forbid_unless: actor.platform_admin? == true
  authorize_if: always true
```

### `Axonn.Metering.OffboardedTenant`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `surrogate` | `String` | no | yes | -- |

#### Identities

- `unique_surrogate`: `surrogate`

#### Actions

- **`mark`** (`create`)
  - Records that the tenant behind `surrogate` was offboarded. Idempotent: marking it again is the same row. 
  - change `Axonn.Resource.Changes.ReportTenant`
- **`read`** (`read`, primary)
  - Every offboarded tenant's surrogate. Platform-side only.

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  always true
Then:
  forbid_if: always true
```

### `Axonn.Metering.SpendAuthorization`

**Multitenancy:** none declared. Isolation for this resource is by placement or policy, not by strategy -- see the resource moduledoc for which, and why.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `actor_ref` | `String` | yes | yes | -- |
| `amount_usd` | `Decimal` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `lifted_by` | `Atom` | no | yes | -- |
| `occurred_at` | `UtcDatetimeUsec` | no | yes | -- |
| `reason` | `String` | yes | yes | -- |
| `run_ref` | `String` | no | yes | -- |
| `tenant_ref` | `String` | no | yes | -- |

#### Actions

- **`record`** (`create`)
  - Records one lift of a run's budget.
  - change set_attribute(attribute: `:occurred_at`, value: _opaque (function)_, new?: `true`)
  - change `Axonn.Metering.Changes.DeidentifyLateWrite`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`read`** (`read`, primary)
  - The caller's tenant's spend authorisations, one per lift.
- **`deidentify`** (`update`)
  - Rewrites the tenant reference at offboarding and forgets who lifted.
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action.type == :read
Then:
  authorize_if: tenant_ref == {:_context, :tenant_id}
  
When:
  action.type in [:create, :update, :destroy]
Then:
  forbid_unless: actor.platform_admin? == true
  authorize_if: always true
```

<!-- ash-derived:end -->
