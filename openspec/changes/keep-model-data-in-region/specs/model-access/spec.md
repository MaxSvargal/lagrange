## ADDED Requirements

### Requirement: `model-access/FR-063` — a binding states where its calls are processed, and a deployment states where its data may go

Every provider binding SHALL declare the jurisdiction its calls are
processed in; a binding whose provider takes a region from the environment
SHALL derive the jurisdiction from that region at boot, and a region with
no mapping SHALL stop the boot naming the region. A deployment MAY declare
a residency: for each data class, the jurisdictions its data may be sent
to. A deployment with no residency SHALL resolve bindings exactly as before
this requirement.

#### Scenario: a region maps to a jurisdiction {#model-access/FR-063/S1}
- **GIVEN** a Bedrock binding with `AWS_REGION=eu-central-1`
- **WHEN** the platform boots
- **THEN** the binding's jurisdiction is the one that region maps to

#### Scenario: an unmapped region stops the boot {#model-access/FR-063/S2}
- **WHEN** a binding's region has no mapping
- **THEN** the boot stops naming the region

### Requirement: `model-access/FR-064` — a step sends only the data classes the residency allows, or fails before the call

A model step SHALL declare the data classes it `sends`. An attribute the
product marks `sensitive?` is of class `:personal`. A prompt variable bound
to a classified attribute SHALL render only for a step whose `sends` lists
that class; otherwise rendering SHALL fail naming the variable and the
class. Resolution SHALL keep only bindings whose jurisdiction the
deployment's residency allows for every class the step sends. When none is
left the step SHALL fail with `:no_resident_provider` before any request is
made, and the failure SHALL name the classes and the allowed jurisdictions.

#### Scenario: personal data stays in the country {#model-access/FR-064/S1}
- **GIVEN** a deployment whose residency allows `:personal` only in `:ru`, and bindings in `:us` and `:ru`
- **WHEN** a step that sends `:personal` resolves
- **THEN** it binds the `:ru` binding

#### Scenario: no resident binding, no call {#model-access/FR-064/S2}
- **GIVEN** the same residency and only a `:us` binding
- **WHEN** the step runs
- **THEN** it fails with `:no_resident_provider` and no request reaches any provider

#### Scenario: an undeclared class does not render {#model-access/FR-064/S3}
- **WHEN** a step that declares `sends: []` renders a prompt using a counterparty's phone, marked `sensitive?`
- **THEN** rendering fails naming the variable and `:personal`

### Requirement: `model-access/FR-065` — an in-region model is bound through an adapter with its own guarantee row

An `Api.Provider` implementation for an OpenAI-compatible chat API SHALL
let a deployment bind a model served in a chosen jurisdiction, with its
base URL and key from the environment. Its usage SHALL be metered in the
same consumption shape as the other providers. Its row in the guarantee
table SHALL state each guarantee it provides. Its catalog model SHALL be
marked as not supporting tool use, and a step that calls tools SHALL NOT
resolve to it.

#### Scenario: a self-hosted model is metered like any other {#model-access/FR-065/S1}
- **GIVEN** a binding to an OpenAI-compatible endpoint in `:ru`
- **WHEN** a step's call returns 1 200 input and 300 output tokens
- **THEN** consumption records them against the tenant in the same shape as an Anthropic call

#### Scenario: a model without tool use keeps a tool step off the adapter {#model-access/FR-065/S2}
- **GIVEN** the adapter's catalog model does not support tool use
- **WHEN** a step that calls tools resolves under a residency that allows only that binding
- **THEN** it fails with `:no_resident_provider` naming the missing tool use
