## Context

`lagrange_host` roles already remove single things they once made
(`databases/tasks/ci_role_absent.yml`, `platform/tasks/caddy_package.yml`,
`loop_host/tasks/checkouts.yml`), each by hand-written `state: absent`
tasks in the role that made them. A tool that no role made, or whose
role is gone, has no such home. `host_context` defaults the variables
more than one role reads, and `lagrange_env_renames` is the precedent
for a declared list that a converge acts on.

## Goals / Non-Goals

**Goals:**
- A retirement is a reviewed diff in host vars, not an ssh session.
- A wrong entry cannot take a product's data.

**Non-Goals:**
- A general file-removal language; the entry has fixed kinds.

## Decisions

**D1. One declared list, fixed kinds.**

```yaml
lagrange_retired_tools:
  - name: pawl
    paths: [/opt/pawl]                 # absolute; dirs and files
    home_paths: [.local/bin/pawl]      # under each account in `accounts`
    accounts: [shop, shop-ci]          # names from lagrange_accounts
    profile_lines: ['^export PAWL_HOME=']  # regexps over ~/.profile and ~/.bashrc
    units: [pawl-gc.timer, pawl-gc.service]
    databases: ['%_pawl_%']            # SQL LIKE patterns
```

Every key but `name` is optional. Alternative: free shell commands per
entry. Rejected: not idempotent by construction, and not checkable in
check mode.

**D2. A guard runs first and stops the whole step.** Before any
removal, one task asserts each `paths` entry is absolute, normalised,
and under `/opt`, `/srv`, `/var/lib`, `/usr/local` or a listed
account's home but not equal to one of those roots; each `home_paths`
entry is relative with no `..`; and no `databases` pattern matches a
database the inventory's products declare (`lagrange_host_products`'
database names, read from the same facts `databases` uses). A
violation fails naming the entry and item. Removing data a product
needs is the harm that justifies a refusal.

**D3. Each kind uses the idempotent module.** `ansible.builtin.file
state: absent` for paths; `ansible.builtin.lineinfile state: absent
regexp:` for profile lines; `ansible.builtin.systemd_service` stop and
disable, then the unit file absent and a daemon reload, only when the
unit exists; `community.postgresql.postgresql_db state: absent` for
each name `postgresql_query` lists from `pg_database WHERE datname
LIKE`, run as the cluster's admin. All of them honour check mode, and
a `debug` task prints the list of items found in check mode.

**D4. A role of its own, in every play.** `roles/retired_tools`,
tagged `retired_tools`, listed in `roles.exs` under `host`, `tenant`
and `loop`, last in each so it runs after the roles that might still
own an item. `lagrange_retired_tools: []` is defaulted in
`host_context`.

Enforcement: `deployment/FR-300` S1 to S4 as a Molecule scenario run
from `retired_tools_test.exs` under `:integration_docker`; the second
converge's `changed=0` is S1's last check.

### Reuse record

- `ansible.builtin.file`, `lineinfile`, `systemd_service` and
  `community.postgresql.postgresql_db` / `postgresql_query`: adopted
  (D3); `community.postgresql` is already used by `databases`.
- `host_context` defaults and `lagrange_env_renames`: the pattern for a
  declared list (D4).
- `databases/tasks/ci_role_absent.yml`: read as the precedent for a
  guarded removal; kept in its role.
- `lagrange_accounts` in `host_context`: the account names `accounts:`
  must come from.

## Risks / Trade-offs

- [A `LIKE` pattern matches more than intended] → D2 refuses any match
  with a product's declared database, and check mode lists every match
  before a person runs it for real.
- [A profile regexp removes a line someone still needs] → the regexp
  is per entry and reviewed in the diff; S1 asserts the other lines stay.
- [An entry stays in vars forever] → harmless: a second converge
  reports no change. Task 2.2's usage rule says to drop an entry once
  every host converged it.

## Migration Plan

Lagrange first. A product adds an entry, runs `mix host.converge
--check`, reads the list, then converges. Rollback: remove the entry;
removed items are not restored.
