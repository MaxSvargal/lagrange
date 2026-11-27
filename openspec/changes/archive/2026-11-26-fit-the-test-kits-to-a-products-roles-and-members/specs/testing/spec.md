## ADDED Requirements

### Requirement: `testing/FR-1182` - the test template holds a product's owner and application roles

When a product names an owner role and an application role for its
test database, the template SHALL be built with the migrations run as
the owner role, every table and sequence SHALL stay owned by the owner
role, the application role SHALL hold only the privileges the
product's role setup grants it, and the suite SHALL connect as the
application role. The template's name SHALL change when either role
changes. With one role named, the template SHALL be built as
`testing/FR-921` describes.

#### Scenario: owner and application roles {#testing/FR-1182/S1}
- **GIVEN** a product whose test config names owner role `shop_owner` and application role `shop_app`
- **WHEN** its suite starts and a test reads the owner of one of its tables and writes a row
- **THEN** the table's owner is `shop_owner`, the suite's connection is `shop_app`, and the write succeeds

#### Scenario: the application role cannot alter a table {#testing/FR-1182/S2}
- **GIVEN** the suite of S1
- **WHEN** a test connected as `shop_app` runs `ALTER TABLE` on one of the product's tables
- **THEN** the database refuses it with `must be owner`, as it does in production

#### Scenario: a changed owner role builds another template {#testing/FR-1182/S3}
- **GIVEN** a template built for `shop_owner` and `shop_app`
- **WHEN** a suite starts with owner role `shop_admin` and the same application role
- **THEN** it builds and uses a template of another name, and the first template is left as it was

### Requirement: `testing/FR-1183` - one helper signs a member in for a LiveView test

The web test kit SHALL provide a helper that, given a conn and a
member, returns a conn whose session holds that member signed in to
that member's tenant as a completed sign-in would leave it, so that a
LiveView mount on that conn runs as the member. A product SHALL be able
to name its own sign-in function once, and the helper SHALL then call
it instead. The routes suite's and journeys' `sign_in_as:` SHALL accept
the helper. A member with no tenant SHALL fail the helper naming the
member, before any request.

#### Scenario: a member mounts a members-only LiveView {#testing/FR-1183/S1}
- **GIVEN** a fixture web app on the platform's accounts with a LiveView behind sign-in that shows the current member's email and tenant, and a member of tenant `acme`
- **WHEN** a test signs the member in with the helper and mounts the LiveView
- **THEN** the mount succeeds and shows the member's email and `acme`, with no redirect to sign-in

#### Scenario: a product's own sign-in function {#testing/FR-1183/S2}
- **GIVEN** a fixture product whose config names its own sign-in function
- **WHEN** a test signs a member in with the helper
- **THEN** the product's function is called once with the conn and the member, and the mount runs as that member

#### Scenario: a member with no tenant {#testing/FR-1183/S3}
- **GIVEN** a user who belongs to no tenant
- **WHEN** a test signs the user in with the helper
- **THEN** the helper fails naming the user and that no tenant was found, and no request was made
