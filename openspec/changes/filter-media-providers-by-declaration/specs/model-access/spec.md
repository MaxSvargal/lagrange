## ADDED Requirements

### Requirement: `model-access/FR-057` — a filter chooses among a modality's providers

A release's route for a modality SHALL name one provider or an ordered list. A
release SHALL be able to name one module implementing the provider filter behaviour,
which answers for a provider and the request's facts (tenant, modality, operation and
the data class the caller states). The gateway SHALL ask the filter before it estimates,
reserves or sends anything, and SHALL use the first configured provider in the order
that the filter allows. A filter that raises SHALL count as refusing that provider.
When none is allowed, the caller SHALL receive the sentence of an unconfigured
modality, and no provider SHALL receive anything.

#### Scenario: a refused provider is passed over {#model-access/FR-057/S1}
- **GIVEN** a route listing fake providers `first` and `second`, and a filter refusing `first`
- **WHEN** a request for that modality is made
- **THEN** `second` receives the job and `first`'s store is empty

#### Scenario: no provider left {#model-access/FR-057/S2}
- **GIVEN** a filter refusing every provider listed for a modality
- **WHEN** a request is made inside a run
- **THEN** the caller receives the modality's unavailable sentence, no fake holds a job, and the run's reserved amount is unchanged

#### Scenario: a filter that raises sends nothing {#model-access/FR-057/S3}
- **GIVEN** a filter that raises for a provider, and a route listing only that provider
- **WHEN** a request is made
- **THEN** the caller receives the unavailable sentence and the fake holds no job

#### Scenario: the data class decides {#model-access/FR-057/S4}
- **GIVEN** a route listing `first` and `second`, and a filter refusing `first` for the class `personal`
- **WHEN** one request states class `personal` and another states no class
- **THEN** the first goes to `second` and the second goes to `first`

#### Scenario: no filter behaves as today {#model-access/FR-057/S5}
- **GIVEN** a release that names no filter, with one binding for a modality
- **WHEN** a request is made
- **THEN** it goes to that binding, and `model-access/FR-046/S2` gives the same outcome

### Requirement: `model-access/FR-058` — a provider receives no tenant identity, and operators hear what was left out

The request a provider receives SHALL hold the operation's own fields and input URLs,
and SHALL hold no tenant id, run id, name or email. An input URL SHALL carry an opaque
key that names no tenant. The first time on a node that a filter leaves a provider out
of a modality, operators SHALL receive one telemetry event and one log line naming the
provider and modality, and never the tenant's data. At boot, a provider the filter
refuses with no tenant and no data class SHALL produce a warning naming it, and the
release SHALL still start.

#### Scenario: nothing in the request names the tenant {#model-access/FR-058/S1}
- **GIVEN** a fake provider that stores the request it received, and a request with one stored input for a tenant
- **WHEN** the job is submitted
- **THEN** the stored request's text contains neither the tenant's id nor the run's id, and its input URL fetches the input's bytes

#### Scenario: operators are told once {#model-access/FR-058/S2}
- **GIVEN** a filter refusing a provider for class `personal`
- **WHEN** three such requests are made on one node
- **THEN** one `provider_left_out` event names that provider and modality, and every request reached the allowed provider

#### Scenario: an outright refusal warns at boot and still boots {#model-access/FR-058/S3}
- **GIVEN** a route listing a provider that the filter refuses with no tenant and no data class
- **WHEN** the release's boot checks run
- **THEN** the results hold a warning naming that provider and modality, and the release starts

## MODIFIED Requirements

### Requirement: `model-access/FR-046` — one gateway routes every media modality, and a modality without a credential is absent

Every media request SHALL go through one gateway. The gateway SHALL take
the modality (image, video, speech, avatar or transcription, which is
speech to text and returns word timings), the operation (`generate`,
`remove_background` or `transcribe`), the tenant and the request, and
route it to a provider the release's configuration lists for that modality,
chosen by `model-access/FR-057`.
The image calls of `model-access/FR-036` SHALL go through it, with their
outcomes unchanged.

A modality with no configured credential SHALL be absent, and so SHALL a
modality whose every provider the filter refuses with no tenant and no data class:

- its tools are offered to no agent;
- every control that would use it says the modality is not configured on
  this deployment;
- a run completes without it, where its flow allows.

A missing credential, a refusal, a safety block and an unreachable provider
SHALL each reach the caller as a sentence it can act on.

#### Scenario: an unconfigured modality is not offered {#model-access/FR-046/S1}
- **WHEN** video has no credential and image does
- **THEN** a run's tools list `generate_image` and not `generate_video`, and the shell's video control says video is not configured

#### Scenario: images keep their behaviour through the gateway {#model-access/FR-046/S2}
- **WHEN** the image calls of `model-access/FR-036` run through the gateway
- **THEN** each of FR-036's scenarios gives the same outcome as before

#### Scenario: a request names its operation {#model-access/FR-046/S3}
- **WHEN** a request for the image operation `remove_background` goes to a provider that declares only `generate`, and a request for `transcribe` goes to a configured transcription provider
- **THEN** the first is refused before it is sent, and the second returns word timings

#### Scenario: a modality the filter closes is not offered {#model-access/FR-046/S4}
- **GIVEN** a filter refusing every provider of video outright, and image open
- **WHEN** a run's tools are listed
- **THEN** they list `generate_image` and not `generate_video`
