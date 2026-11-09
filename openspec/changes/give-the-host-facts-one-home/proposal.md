## Why

Nineteen variables are defaulted in more than one role: `lagrange_product` in seventeen, `lagrange_host_tenant` in fourteen, `lagrange_host_products` in seven, `lagrange_secrets_dir` in six, and the host's rows, guests and other tenants in three or four each. Today the copies agree, but each is edited by hand, and a role that reads a name it does not default (as `media_programs` read `lagrange_host_owner`) breaks only in the play that lacks it. A register that reused a default's name leaked from the host play into the tenant play on staging (2026-11-08); `deployment/FR-230` now forbids that, but the duplicated defaults are the same class of fault.

## What Changes

- **A `host_context` role holds the host facts.** Its defaults are the names more than one role reads: the product, the host's rows, products, guests and other tenants, whether the play is a tenant play, the installer, the accounts, the secrets and storage directories, and the rest of the nineteen. It has no tasks.
- **Every role that reads one depends on it.** Its `meta/main.yml` lists `host_context`, so a role converged alone, as a Molecule scenario does, sees the same values as the generated site. Ansible runs a dependency with no parameters once per play.
- **A name has one default.** Each copy outside `host_context` is deleted.
- **A test keeps it so.** No variable is defaulted in two roles, and a role that reads a `host_context` name lists the dependency.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: each role variable has one default, and the host facts live in one role.

## Impact

- `lagrange_host`: new `roles/host_context`, nineteen names removed from role defaults, `meta/main.yml` of each reading role.
- `lagrange_hosting`, `lagrange_model_access`, `lagrange_browser`: their roles drop `lagrange_product` and the other shared defaults and depend on `host_context`.
- Products: none. A product role may depend on `host_context` too.

## Non-Goals

- Moving a name only one role reads.
- Renaming any variable.

## Consumers

- Axonn and Reelsberry converge every role through the generated site; values do not change.
