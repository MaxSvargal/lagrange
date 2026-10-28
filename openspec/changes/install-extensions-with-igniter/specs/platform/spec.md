## ADDED Requirements

### Requirement: `platform/FR-074` — an extension installs in one idempotent command

Each extension package SHALL ship an Igniter task `<package>.install` that
adds the extension to the product's `extensions` section and writes each of
its configuration keys that the product does not set. Running it a second
time SHALL change no file. It SHALL never overwrite a value the product
already sets.

#### Scenario: an extension is installed {#platform/FR-074/S1}
- **WHEN** `mix igniter.install lagrange_storage` runs in a product without storage
- **THEN** the product's `extensions` lists storage, its keys are in `config/runtime.exs`, and the doctor passes

#### Scenario: a second install changes nothing {#platform/FR-074/S2}
- **WHEN** the same installer runs again
- **THEN** no file changes
