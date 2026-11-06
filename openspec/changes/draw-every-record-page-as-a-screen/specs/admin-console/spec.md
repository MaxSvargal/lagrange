## ADDED Requirements

### Requirement: `admin-console/FR-062` - an admin screen is a screen with refused writes

The admin console's base for a screen over a resource SHALL be the web
shell's screen with create, edit and delete refused, plus the admin's
step-up and per-row offers. An admin screen SHALL NOT show create, edit
or delete whatever the resource's policies allow.

#### Scenario: a policy that allows edit {#admin-console/FR-062/S1}
- **GIVEN** an admin screen over a resource whose policies let the operator update
- **WHEN** the operator opens a row
- **THEN** no edit, new or delete button shows, and the row's item actions do

#### Scenario: one base {#admin-console/FR-062/S2}
- **GIVEN** the admin kit's compiled modules
- **WHEN** the modules using `AshBackpex.LiveResource` directly are listed
- **THEN** the list holds `LagrangeWeb.Screen` only
