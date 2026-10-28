## ADDED Requirements

### Requirement: `platform/FR-070` — a serving release reads configuration, not the OS environment

Framework code that runs while a release serves SHALL read deployment values
from application configuration, which the product sets in its runtime
configuration, and SHALL NOT read OS environment variables. Tooling that runs
outside a serving release, the test kit, child-process environment
passthrough and code compiled into generated applications are exempt.

#### Scenario: a product maps its own variable {#platform/FR-070/S1}
- **WHEN** a product sets the identity base URL from `REELSBERRY_BASE_URL` in its runtime configuration and exports no `IDENTITY_BASE_URL`
- **THEN** sign-in links carry that URL

#### Scenario: an unset secret is reported at boot, not mid-action {#platform/FR-070/S2}
- **WHEN** a release starts without the metering deidentification key configured
- **THEN** the boot reports the missing key by its config name
- **AND** no tenant deletion fails halfway on it

#### Scenario: a missing identity key stops the boot {#platform/FR-070/S3}
- **WHEN** a release starts with `identity_from` unset and a deidentification key of 16 bytes
- **THEN** the boot raises once, naming `identity_from` and the short key
- **AND** no child of the supervision tree starts

#### Scenario: both rates keys are set during the rename window {#platform/FR-070/S4}
- **WHEN** a product sets `Lagrange.Billing, rates:` and the old `Lagrange.Billing.Rates, rates:` to different values
- **THEN** conversions use the `Lagrange.Billing` rates
- **AND** the boot logs one warning naming the old key
