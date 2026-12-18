## ADDED Requirements

### Requirement: `testing/FR-2190` - the tenant table is the product's to name

`LagrangeTestKit.Database.delete_tenant!/2` and the world sweep SHALL delete a tenant's own row from the table `tenant_table:` of `config :lagrange_test_kit, LagrangeTestKit.Database` names, and from `tenants` when the key is unset.

#### Scenario: a declared tenant table is cleaned {#testing/FR-2190/S1}
- **GIVEN** `tenant_table: "kit_companies"` and a committed row of that table
- **WHEN** `delete_tenant!/2` runs for the row's id
- **THEN** the row is gone

#### Scenario: the default is unchanged {#testing/FR-2190/S2}
- **GIVEN** no `tenant_table:` key
- **WHEN** `Database.tenant_table/0` is read
- **THEN** it returns `"tenants"`
