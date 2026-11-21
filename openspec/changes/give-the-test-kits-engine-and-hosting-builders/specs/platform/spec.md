## ADDED Requirements

### Requirement: `platform/FR-332` — the components pages call and the generator's dependency list are stated

`LagrangeWeb.Layouts` and `LagrangeWeb.Live.PasskeyOffer` SHALL be tagged `tier: :public`, and `LagrangeGen` SHALL be tagged `tier: :extension`. Each SHALL have its public functions in its package's `api.snapshot`.

#### Scenario: the web kit's page components are public {#platform/FR-332/S1}
- **WHEN** the web kit's moduledoc metadata and `api.snapshot` are read
- **THEN** `LagrangeWeb.Layouts` and `LagrangeWeb.Live.PasskeyOffer` carry `tier: :public`, and the snapshot lists `LagrangeWeb.Layouts.flash_group/1` and `LagrangeWeb.Live.PasskeyOffer.notice/1`

#### Scenario: the generator's dependency list is an extension point {#platform/FR-332/S2}
- **WHEN** the generator's moduledoc metadata and `api.snapshot` are read
- **THEN** `LagrangeGen` carries `tier: :extension`, and the snapshot lists `LagrangeGen.dependencies/0`
