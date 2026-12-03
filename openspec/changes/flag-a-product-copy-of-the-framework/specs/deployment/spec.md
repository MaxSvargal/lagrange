## ADDED Requirements

### Requirement: `deployment/FR-316` - an inventory key equal to its role default is reported

`mix host.inventory_defaults` SHALL report each key in a product's inventory whose value equals the default of the package role that declares that key, naming the file, the key and the role. `mix host.inventory_defaults --fix`, the fix of the preset step `inventory_defaults`, SHALL remove such keys. A key marked as kept on purpose SHALL NOT be reported.

#### Scenario: a repeated default {#deployment/FR-316/S1}
- **GIVEN** a product inventory setting a key to the value the declaring role's `defaults/main.yml` gives it
- **WHEN** `mix host.inventory_defaults` runs
- **THEN** it reports the file, key and role, and after `mix host.inventory_defaults --fix` the key is gone and the rendered variables are unchanged

#### Scenario: a key kept on purpose {#deployment/FR-316/S2}
- **GIVEN** the same key with a `# keep:` comment and a reason on its line
- **WHEN** `mix host.inventory_defaults` runs
- **THEN** it reports nothing for that key
