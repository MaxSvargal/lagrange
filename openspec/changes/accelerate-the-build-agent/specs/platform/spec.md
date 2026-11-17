## ADDED Requirements

### Requirement: `platform/FR-273` — a generator lists a resource's rows on the owner page

`mix lagrange_gen.gen.owner_list RESOURCE` SHALL put on the owner area's
index page at `/owner` a table of the resource's rows, newest first by
its first timestamp of `inserted_at`, `created_at` or `updated_at`, at
most 100, with one column per public attribute that is neither its
primary key nor sensitive, and SHALL write the application's test that
the owner sees it. It SHALL add the owner area when the application has
none, a second run for one resource SHALL change nothing, and the
generator menu the coder reads from `lagrange_gen`'s sources SHALL offer
it.

#### Scenario: two resources are listed on /owner {#platform/FR-273/S1}
- **GIVEN** an application with an `Order` resource
- **WHEN** the generator runs for `Order`, then for `Test.Content.Booking`, then for `Order` again
- **THEN** the owner page holds one "Orders" table and one "Bookings" table beside its owner links, and the application has the test that the owner sees "Orders"

#### Scenario: the coder's menu offers it {#platform/FR-273/S2}
- **WHEN** the generator menu is read from `lagrange_gen`'s sources
- **THEN** it holds `owner_list`, whose line names `/owner`
