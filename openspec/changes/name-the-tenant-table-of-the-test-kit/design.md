## Context

`LagrangeTestKit.Database.delete_tenant!/2` and the world sweep delete a tenant's own row from the fixed table `tenants`. A product whose tenant resource lives in another table leaves its committing tests' rows behind (`testing/FR-2190`).

## Goals / Non-Goals

**Goals:** the table of the tenant rows is the product's to name; an unset key behaves as today.

**Non-Goals:** deriving the table from a tenant resource module; any change to which other tables the sweep cleans.

## Decisions

- **D1. A config key of the kit's own.** `tenant_table:` of `config :lagrange_test_kit, LagrangeTestKit.Database`, default `"tenants"`, read by `Database.tenant_table/0`. *Alternative:* take a tenant resource module and read its table. Rejected: the kit names no product resource, and a table name is all the delete needs.
- **D2. One reader for both callers.** `delete_tenant!/2` and the world sweep both call `tenant_table/0`, so the two cannot disagree.
- **D3. The default is the old literal.** A product that sets nothing sees no change (`testing/FR-2190/S2`).

## Risks / Trade-offs

- [A misspelt table name fails the delete] -> the delete raises on an unknown table, so the misconfiguration shows in the first test run.
- [A product with two tenant tables] -> out of scope; one key names one table.

## Migration Plan

No data. Rollback: revert; the sweep deletes from `tenants` again.

## Open Questions

None.

## Forward review

### Related changes

None extended or superseded: `mix gatehouse.openspec.related "test kit tenant table"` finds no open change on the kit's tenant cleanup.

### Options

Two-way door: one optional config key with the old literal as its default; reverting it restores the fixed table.

### Load and time budget

n/a: one table name read from application config per delete; no loop and no new query.

### Complexity

O(1) per call; the delete it feeds is one statement per tenant row.

### Resource bounds

n/a: starts no process, file or connection; a failed delete leaves the row, as today.

### Recursion and re-entry

n/a: `tenant_table/0` reads config and calls nothing.

### Failure and degraded mode

An unknown table makes the delete raise in the test that called it, naming the table; an unset key keeps the old behaviour.

### Security and tenancy

n/a: the key is test configuration; the kit only deletes the rows of the tenant it was given.

### Public interface

New: `LagrangeTestKit.Database.tenant_table/0` and the `tenant_table:` key. Unchanged: `delete_tenant!/2` and its callers.

### Observability

The number of committed tenant rows left after a test run (`tenant_cleanup_misses`, the change's metric); it reads zero once a product names its table.

### Second and third step

A product with several tenant-like tables would need a list; at that point the key becomes a list with the same default.
