## ADDED Requirements

### Requirement: `web-shell/FR-430` - a screen works over a tenant-scoped resource

A screen over a tenant-scoped resource SHALL compile, and SHALL read,
create, update and delete rows in the tenant of the organization the
session signed in. A row of another tenant SHALL NOT be listed or
opened.

#### Scenario: two organizations {#web-shell/FR-430/S1}
- **GIVEN** a screen over a tenant-scoped fixture resource, a row in organization A and a row in organization B
- **WHEN** a member of A opens the screen's list
- **THEN** it shows A's row only, and opening B's row's path answers not found

#### Scenario: create in the session's tenant {#web-shell/FR-430/S2}
- **GIVEN** the screen of S1 and a member of A allowed to create
- **WHEN** the member creates a row through the screen's form
- **THEN** the row's `tenant_id` is A's

### Requirement: `web-shell/FR-419` - the generator writes screens

The entity and page generators SHALL write one `use LagrangeWeb.Screen`
module per entity with a record page, of 20 lines or fewer, and SHALL
write no LiveView, template or component of their own for it.

#### Scenario: an entity with a record page {#web-shell/FR-419/S1}
- **GIVEN** a fixture product and a plan entity `item` marked `record_page` with fields `name` and `price`
- **WHEN** `mix lagrange_gen.gen.entity item` runs and the product's tests run
- **THEN** the product holds one new screen module of 20 lines or fewer naming `name` and `price`, no new `*_live.ex` file, and its record page answers 200 for a member
