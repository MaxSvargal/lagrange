# metering Specification

## Purpose
The authoritative account of what was consumed, what it cost, and on whose
behalf — kept in the platform's public schema so it outlives the tenant it
describes, and isolated by policy rather than by placement. The structure lives
in `Axonn.Metering` and is derived by `mix openspec.ash.sync`.

## Requirements

### Requirement: `metering/FR-001` — a tenant reads its own consumption and no one else's

A tenant scope SHALL be able to read the consumption records referencing it, and
SHALL read no record referencing another tenant.

`Lagrange.Metering.ConsumptionRecord`'s moduledoc notes that a defect here exposes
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

See `openspec/adr/0004-a-backend-adapter-is-read-not-inhabited.md`.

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

`015-FR-024` states this rule about `credential_funding_source/2`'s return value.

A consumption record's `funding_source` MUST come from an observation of the invocation
— the harness's own report of which credential it authenticated with. Where no funding
source was established, the write MUST become an `AccountingGap`, never a row defaulted
to `:platform_supplied`. A caller MUST NOT be able to declare its own: billing that the
caller can assert is billing the platform cannot audit.

Evidence: [2026-09-17-remediate-architecture-review](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-17-remediate-architecture-review/specs/metering/spec.md).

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

Evidence: [2026-09-26-invoke-and-meter-a-delegated-call-in-one-place](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-26-invoke-and-meter-a-delegated-call-in-one-place/specs/metering/spec.md).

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

Consumption that was lost is found by the run that spent it.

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

Evidence: [2026-10-13-platform-credential-spend-is-platform-spend](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-13-platform-credential-spend-is-platform-spend/specs/metering/spec.md).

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

Why: the interrupt is how the platform ends the turn on the run's behalf, and the harness's terminal event is the only measurement there is.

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
the credits it may spend. A plan bills overage only through a live
subscription whose plan prices overage above zero in the subscription's
currency; a paid plan without one SHALL have a hard limit like a free one.
A plan that bills overage SHALL have no hard limit; its runs are bounded by
their run budgets alone. A past-due tenant keeps its paid plan's terms
(`billing/FR-006`).

#### Scenario: a free tenant past its allowance is at its hard limit {#metering/FR-036/S1}
- **WHEN** a free tenant with no grants has used 30 of its 30 included credits this period
- **THEN** it is at its hard limit, and its standing names the renewal date

#### Scenario: a paid tenant past its allowance is not {#metering/FR-036/S2}
- **WHEN** a tenant subscribed to a plan that prices overage has used more credits than its plan includes
- **THEN** it is not at its hard limit

#### Scenario: a grant moves the hard limit {#metering/FR-036/S3}
- **WHEN** a free tenant has used its 30 included credits and holds a grant with 500 credits left
- **THEN** it is not at its hard limit, and its standing shows 500 credits left

#### Scenario: a paid plan with no overage price stops {#metering/FR-036/S4}
- **WHEN** a tenant subscribed to a paid plan with no overage price, and no grants, has used all its included credits
- **THEN** it is at its hard limit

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

### Requirement: `metering/FR-038` — a call's standing counts the whole period and reads only what is recent

The standing a model call is checked against (`metering/FR-036`) SHALL
count every consumption row of the tenant's current period, including a
row recorded since the previous check and a row whose `occurred_at` is
earlier than rows already counted. Reading it SHALL NOT recount the
period's rows on every call: a node SHALL keep the totals of the rows
inserted before a watermark trailing the clock by more than any
transaction lasts, and add the rows inserted after it.

#### Scenario: consumption recorded between two checks is counted {#metering/FR-038/S1}
- **WHEN** a tenant's standing is read, then consumption is recorded for it, one row of it backdated to earlier in the period, and the standing is read again
- **THEN** the second standing's credits used equal a full recount of the period

#### Scenario: a free tenant that crossed its allowance is parked at its next call {#metering/FR-038/S2}
- **WHEN** a free tenant's standing was read below its allowance, then a call's consumption takes it to its allowance
- **THEN** the next standing is at its hard limit

#### Scenario: totals settled behind the watermark are kept {#metering/FR-038/S3}
- **WHEN** a standing is read again after its watermark has advanced past rows it counted as recent
- **THEN** its credits used are unchanged, and a row recorded after that is still counted

### Requirement: `metering/FR-039` — one model call makes one metering insert

The units of one model call SHALL be enqueued in one insert, and a unit that cannot be enqueued SHALL still become its own accounting gap.

#### Scenario: a call with five units {#metering/FR-039/S1}
- **WHEN** a model call reports requests, input, output, cached and cache-creation tokens
- **THEN** one insert enqueues five jobs, and running the call's identity twice writes each unit once

#### Scenario: the insert is refused {#metering/FR-039/S2}
- **WHEN** the insert fails
- **THEN** each of the five units is recorded as a gap, and the call's result is unchanged

### Requirement: `metering/FR-043` — a product can weight cache reads in platform credit usage

A product MAY set the weight of platform-funded cache-read tokens relative to
ordinary input. The default SHALL be full weight. Credit usage for the open
period and its allowance, hard limit and applicable overage SHALL apply the
same weight before rounding. Raw usage, provider costs, and settled charges
SHALL retain their recorded values.

#### Scenario: cache reads are counted at the product's rate {#metering/FR-043/S1}
- **GIVEN** a product weights platform-funded cache reads at one tenth
- **AND** a tenant's 125-credit allowance uses 50,000 weighted tokens per credit
- **WHEN** the open period has 17,152,854 cache-read tokens and 922,928 other ordinary agent tokens
- **THEN** its unrounded usage is 52.764268 credits
- **AND** displayed usage and hard-limit standing use the same weighted usage
- **AND** the tenant is below its hard limit

#### Scenario: the full rate is the default {#metering/FR-043/S2}
- **GIVEN** a product that has selected no cache-read weight
- **WHEN** a tenant consumes platform-funded cache-read tokens
- **THEN** each cache-read token counts the same as an ordinary input token

#### Scenario: billing applies the same weight with mixed usage {#metering/FR-043/S3}
- **GIVEN** a product with a cache-read weight and a tenant with platform-funded tokens, tenant-funded tokens, cache writes, and separately priced image usage
- **WHEN** current-period usage is read for standing and applicable overage
- **THEN** both calculations apply the product weight only to platform-funded cache reads
- **AND** raw token counts, provider cost, and settled charges retain their recorded values

## Declared contract

The declared contract is in [`contract.md`](contract.md), generated by `mix openspec.ash.sync` from the Ash DSL.
