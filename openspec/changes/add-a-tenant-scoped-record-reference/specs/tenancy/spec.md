## ADDED Requirements

Reason (`tenancy/FR-021`): references to "some record" are hand-written per resource and read without the tenant boundary being a property of the reader.

### Requirement: `tenancy/FR-037` — a reference is declared by role, not hand-written

A resource with a `record_reference` section SHALL gain, per `reference` entity, a kind attribute `<role>_type` and an id attribute `<role>_id` and an index over the pair, and per `kind_reference` entity, only `<role>_kind`. A resource with no section SHALL be unchanged.

#### Scenario: a reference adds a pair {#tenancy/FR-037/S1}
- **GIVEN** a resource with `reference :owner`
- **WHEN** its attributes are read
- **THEN** it holds `owner_type` as a string and `owner_id` as a uuid, and no `owner_kind`

#### Scenario: a kind reference adds one attribute {#tenancy/FR-037/S2}
- **GIVEN** a resource with `kind_reference :owner`
- **WHEN** its attributes are read
- **THEN** it holds `owner_kind` and neither `owner_type` nor `owner_id`

### Requirement: `tenancy/FR-038` — a kind is one the registry knows

A write that sets a reference's kind to a value `Registry.kinds/0` does not list SHALL be refused with an error on the kind's attribute.

#### Scenario: an unknown kind {#tenancy/FR-038/S1}
- **GIVEN** a registry listing `"customer"` and a create with `owner_type: "invoice"`
- **WHEN** the create runs
- **THEN** it fails with an error on `owner_type`

#### Scenario: a known kind {#tenancy/FR-038/S2}
- **GIVEN** the same registry and a create with `owner_type: "customer"`
- **WHEN** the create runs
- **THEN** it succeeds

### Requirement: `tenancy/FR-039` — a reference opens only inside its company and rights

`Lagrange.Resource.Reference.resolve/3` SHALL read the target with the given actor and tenant. A target of another tenant, a target the actor may not read, a deleted target and an unregistered kind SHALL each give `{:error, :not_found}`, with one result for all four.

#### Scenario: a target in the tenant {#tenancy/FR-039/S1}
- **GIVEN** a customer in tenant A and an actor of tenant A who may read customers
- **WHEN** the reference is resolved with tenant A
- **THEN** it returns `{:ok, customer}`

#### Scenario: four refusals look alike {#tenancy/FR-039/S2}
- **GIVEN** a customer of tenant A, an actor of tenant B, an actor of tenant A who may not read customers, a deleted customer, and the kind `"ghost"` in no registry
- **WHEN** each is resolved
- **THEN** all four return `{:error, :not_found}` and none returns a different error
