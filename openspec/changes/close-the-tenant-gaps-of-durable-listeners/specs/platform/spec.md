## ADDED Requirements

### Requirement: `platform/FR-140` - an outbox key counts as recorded only in its own tenant

`Lagrange.Outbox` SHALL answer whether an effect's key is recorded for
one tenant: the check SHALL take the tenant and SHALL answer true only
for a row of that effect, key and tenant. A check of a tenant-scoped
effect without a tenant SHALL raise naming the effect. The effects
callback and the effects test kit SHALL pass the tenant they run under.

#### Scenario: the same key in another tenant {#platform/FR-140/S1}
- **GIVEN** effect `invite_mail` recorded with key `k1` in tenant A
- **WHEN** the outbox is asked whether `invite_mail` with key `k1` is recorded in tenant B
- **THEN** it answers false

#### Scenario: no tenant for a tenant effect {#platform/FR-140/S2}
- **WHEN** the outbox is asked about a tenant-scoped effect without a tenant
- **THEN** it raises naming the effect, and answers nothing
