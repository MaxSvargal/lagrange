## ADDED Requirements

### Requirement: `platform/FR-109` — an explained value returns the rows it was computed from

A resource's aggregate or calculation SHALL be able to declare `explain`.
For an aggregate the source rows SHALL be the rows of the aggregate's
relationship path read with the aggregate's filter; for a calculation they
SHALL be the Ash query its declared module returns for the record. Reading
the explanation of a value on one record SHALL return those rows and SHALL
read nothing else.

#### Scenario: a balance explains itself as its movements {#platform/FR-109/S1}
- **GIVEN** an item with an aggregate `balance` summing `quantity` over its movements where `posted == true`, declared with `explain`
- **WHEN** the explanation of one item's balance is read
- **THEN** the posted movements of that item are returned, and no unposted movement and no other item's movement is

### Requirement: `platform/FR-110` — each source row says who wrote it, when and through what

A resource that can be a source SHALL declare which of its attributes hold
its author, its time and its origin. Each row of an explanation SHALL carry
those three, the origin as a reference to the record that wrote it. An
`explain` over a source resource that declares none of them SHALL fail
compilation naming the value and the resource.

#### Scenario: a movement names its document {#platform/FR-110/S1}
- **GIVEN** a movement resource declaring `author :created_by_id`, `time :posted_at` and `origin :document`
- **WHEN** a balance's explanation is read
- **THEN** each returned row carries its author, its posting time and a reference to its document

#### Scenario: a source without provenance does not compile {#platform/FR-110/S2}
- **WHEN** an aggregate declares `explain` over a resource that declares no author, time or origin
- **THEN** compilation fails naming the aggregate and the resource

### Requirement: `platform/FR-111` — rows the reader may not read are counted, never shown

The source rows SHALL be read with the actor's policies and tenant. Rows
of the value's source that the actor's policies hide SHALL be returned as
a count only, with none of their attributes, and no row of another tenant
SHALL be counted.

#### Scenario: a hidden warehouse's movements are only counted {#platform/FR-111/S1}
- **GIVEN** a balance over movements in two warehouses and an actor whose policy hides one warehouse
- **WHEN** the actor reads the explanation
- **THEN** the movements of the visible warehouse are returned and the others are reported as a count, with no quantity, author or document
