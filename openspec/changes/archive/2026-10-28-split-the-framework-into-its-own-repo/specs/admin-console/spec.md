## MODIFIED Requirements

### Requirement: `admin-console/FR-058` — every admin page is mounted and listed once

Every admin LiveResource SHALL be declared once, in `LagrangeAdminWeb.Pages`,
with its path, nav group and label. The router SHALL mount exactly the
declared pages and the sidebar SHALL list exactly the declared pages
grouped as declared. A LiveResource module that is not declared SHALL
fail compilation of the admin app.

#### Scenario: a declared page is reachable from the nav {#admin-console/FR-058/S1}
- **WHEN** an operator signs in and clicks each sidebar entry
- **THEN** each opens its page, and the set of entries equals the set of declared pages

#### Scenario: an undeclared LiveResource fails the build {#admin-console/FR-058/S2}
- **WHEN** a module using `LagrangeAdminWeb.LiveResource` is added without a `Pages` entry
- **THEN** `mix compile` of `axonn_admin` fails and names the module
