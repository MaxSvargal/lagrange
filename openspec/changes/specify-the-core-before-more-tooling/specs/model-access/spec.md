## MODIFIED Requirements

### Requirement: `model-access/FR-047` — a media job is recorded, and its webhook completes it once

Each submitted request SHALL be recorded as a job of its tenant, holding:

- its modality, operation and provider;
- the provider's job reference;
- its status;
- its estimate and its actual cost;
- the run and step that asked for it, if any.

A provider's webhook SHALL be received as an inbound source the product
declares (`webhooks/FR-006`), and SHALL be verified by that provider's
module before anything is read from it. An unverified call SHALL be refused and logged,
changing nothing. A verified webhook SHALL update its job. If the job
belongs to a run, the gateway SHALL send the run the signal for that job
(`agents/FR-480`). A webhook for an unknown or finished job SHALL be
acknowledged and ignored. A job whose webhook does not arrive SHALL be
completed by polling its status.

#### Scenario: a forged webhook changes nothing {#model-access/FR-047/S1}
- **WHEN** a webhook for a pending job arrives with a bad signature
- **THEN** it is refused, the job stays pending, and the refusal is logged with the provider

#### Scenario: a duplicate webhook completes the job once {#model-access/FR-047/S2}
- **WHEN** the same verified completion arrives twice
- **THEN** the job completes once, its result is stored once, and the run receives one signal

