## REMOVED Requirements

### Requirement: `admin-console/FR-058` — every admin page is mounted and listed once

**Reason**: The admin console moves into Axonn, its only user
(`own-the-admin-and-record-pages`). The platform keeps no admin page
and so no registry of them.

**Migration**: Axonn's `apps/axonn_admin` declares its pages in its own
registry, copied from `LagrangeAdminWeb.Pages`.

### Requirement: `admin-console/FR-059` — the platform admin names no product module; the product declares its pages

**Reason**: With the admin console in Axonn there is no platform admin
to keep free of product modules.

**Migration**: None in the platform. Axonn's admin names its own
modules directly.
