## ADDED Requirements

### Requirement: `verification/FR-9159` - the base of a restore action restores a version the row has

For an update action with an argument `version_id` on a resource with a version history (a `has_many` whose destination attribute is `version_source_id`), the derived-example kit SHALL build the generated base by seeding the row, updating it once through one of the resource's update actions, and passing the id of the version that update wrote as `version_id`.

#### Scenario: a restore action passes its generated base {#verification/FR-9159/S1}
- **GIVEN** a resource with a version history and a `restore_version` action that refuses "version not found" when the row has no version with that id
- **WHEN** the kit runs the generated base of `restore_version`
- **THEN** the base answers `:ok`

### Requirement: `verification/FR-9160` - the base seeds only the references an action requires

The derived-example kit SHALL seed a parent row and name it in the generated base's input only for a reference the action requires (listed in `require_attributes`, or on a create an attribute with `allow_nil?: false`, no default and not in `allow_nil_input`, or an argument with `allow_nil?: false`); an optional reference stays unset and is not taken from the draw.

#### Scenario: an optional reference stays unset {#verification/FR-9160/S1}
- **GIVEN** a resource with an optional parent reference and a validation that the parent is in the same store
- **WHEN** the kit builds the generated bases of its create and move actions
- **THEN** neither seeds a parent nor names `parent_id`, and both pass

#### Scenario: a required reference is seeded {#verification/FR-9160/S2}
- **GIVEN** a create action that requires `parent_id` through `require_attributes`
- **WHEN** the kit builds its generated base
- **THEN** it seeds the parent and the store and names their ids in the input

### Requirement: `verification/FR-9161` - a unique row keeps its uuid identity keys whole

`Generator.unique/2` SHALL suffix only the string identity values of a row (`Ash.Type.String`, `Ash.Type.CiString`); a uuid or other non-string identity value stays as drawn.

#### Scenario: a uuid identity key stays a valid uuid {#verification/FR-9161/S1}
- **GIVEN** a resource with the identity `[:tenant_id, :store_id, :code]`, `store_id` a uuid and `code` a string
- **WHEN** a row of it is made unique
- **THEN** `tenant_id` and `store_id` are unchanged and valid uuids, and `code` carries a suffix
