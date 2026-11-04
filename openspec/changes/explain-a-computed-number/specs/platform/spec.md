## ADDED Requirements

### Requirement: `platform/FR-131` — an explained value returns the rows it was computed from

A resource's aggregate or calculation SHALL be able to declare `explain`.
For an aggregate the source rows SHALL be the rows of the aggregate's
relationship path read with the aggregate's filter; for a calculation they
SHALL be the Ash query its declared module returns for the record. The
explanation of a value on one record SHALL be an `Ash.Query` of those rows,
scoped to the record, which the caller reads with its own actor and tenant
and with the attributes it chooses to load; building it SHALL read
nothing.

#### Scenario: a balance explains itself as its movements {#platform/FR-131/S1}
- **GIVEN** an item with an aggregate `balance` summing `quantity` over its movements where `posted == true`, declared with `explain`
- **WHEN** the explanation query of one item's balance is read
- **THEN** the posted movements of that item are returned, and no unposted movement and no other item's movement is

### Requirement: `platform/FR-111` — rows the reader may not read are counted, never shown

The explanation query SHALL be read with the actor's policies and tenant,
as any Ash read is. The source rows of the value that the actor's policies
hide SHALL be available as a count only, for the same record and actor,
with none of their attributes, and no row of another tenant SHALL be
counted.

#### Scenario: a hidden warehouse's movements are only counted {#platform/FR-111/S1}
- **GIVEN** a balance over movements in two warehouses and an actor whose policy hides one warehouse
- **WHEN** the actor reads the explanation query and its hidden count
- **THEN** the movements of the visible warehouse are returned and the others are reported as a count, with no quantity, author or document
