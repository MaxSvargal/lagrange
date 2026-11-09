## MODIFIED Requirements

### Requirement: `model-access/FR-063` — a binding states where its calls are processed, and a deployment states where its data may go

Every provider binding SHALL declare the jurisdiction its calls are
processed in; a binding whose provider takes a region from the environment
SHALL derive the jurisdiction from that region at boot. A region with no
mapping SHALL give the binding no jurisdiction, SHALL NOT stop the boot,
and SHALL be named in a boot warning and by `mix lagrange.doctor`. A
binding without a jurisdiction SHALL NOT resolve for a step while the
deployment declares a residency. A deployment MAY declare a residency:
for each data class, the jurisdictions its data may be sent to. A
deployment with no residency SHALL resolve bindings exactly as before
this requirement.

#### Scenario: a region maps to a jurisdiction {#model-access/FR-063/S1}
- **GIVEN** a Bedrock binding with `AWS_REGION=eu-central-1`
- **WHEN** the platform boots
- **THEN** the binding's jurisdiction is the one that region maps to

#### Scenario: an unmapped region boots with a warning {#model-access/FR-063/S2}
- **GIVEN** a Bedrock binding with `AWS_REGION=ap-northeast-1` and no residency
- **WHEN** the platform boots
- **THEN** the boot completes, one warning names `ap-northeast-1`, and a step resolves to the binding as before

#### Scenario: an unmapped region under a residency {#model-access/FR-063/S3}
- **GIVEN** the binding of S2, another binding in `:eu`, and a residency allowing `:eu` for every class
- **WHEN** a step resolves a binding
- **THEN** it resolves to the `:eu` binding, and never to the binding in `ap-northeast-1`

## ADDED Requirements

### Requirement: `model-access/FR-070` - a model the catalog does not price still counts against budgets

A call to a model the catalog does not price SHALL be priced from the
per-million-token input and output prices the deployment sets in
`OPENAI_COMPATIBLE_USD_PER_MTOK`. Without them, the call SHALL be
priced at the highest input and output prices in the catalog, and the
turn SHALL be marked `cost_estimated`. That price SHALL count toward
`max_budget_usd` and every spending bound of a run as any priced call does. Metered
token counts SHALL stay the call's real counts.

#### Scenario: a price set by the deployment {#model-access/FR-070/S1}
- **GIVEN** `OPENAI_COMPATIBLE_USD_PER_MTOK=0.5,1.5` and a call to the adapter's model that returns 1 000 000 input and 1 000 000 output tokens
- **WHEN** the turn is emitted
- **THEN** its `cost_usd` is 2.0 and it is not marked `cost_estimated`

#### Scenario: no price set, the call still costs {#model-access/FR-070/S2}
- **GIVEN** no `OPENAI_COMPATIBLE_USD_PER_MTOK`, and a call to the adapter's model that returns 1 000 000 input and 1 000 000 output tokens
- **WHEN** the turn is emitted
- **THEN** its `cost_usd` is the catalog's highest input price plus its highest output price, it is marked `cost_estimated`, the step's `total_cost_usd` includes it, and the metered tokens are the adapter's counts

#### Scenario: a budget sees the estimate {#model-access/FR-070/S3}
- **GIVEN** no `OPENAI_COMPATIBLE_USD_PER_MTOK`, and a run whose spending bound is below the price of one estimated call
- **WHEN** a step of the run calls the adapter's model twice
- **THEN** the run stops on its spending bound after the first call, and the second call is not made
