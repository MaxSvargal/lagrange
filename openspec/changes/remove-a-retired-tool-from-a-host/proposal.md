## Why

A tool a product stops using leaves things on its host: install
directories, links in each account's home, lines in each account's
shell environment, and test databases on the host's Postgres. Nothing
in `lagrange_host` removes them, so they are cleaned by hand over ssh,
which the platform forbids, or they stay and drift. RESHER is retiring
the pawl loop (`pawl.conf.sh` makes a test database per run,
`MIX_TEST_PARTITION=_pawl_<run>`), and the loop host's hand stopgaps
(`retire-the-loop-hosts-hand-stopgaps`) are the same job by hand.

## What Changes

- A host's vars may list retired tools. Each names what to remove:
  absolute directories and files, paths relative to each listed
  account's home (links and files), lines in each account's shell
  profile, systemd units and timers, and database name patterns.
- A role step removes exactly those, in every play that converges the
  host, and reports `changed=0` once they are gone.
- In check mode (`mix host.converge --check`) it lists what it would
  remove and removes nothing.
- It refuses, before removing anything, a path outside the allowed
  roots or a database pattern that matches a database the inventory
  declares for a product.

## Non-Goals

- Uninstalling distribution packages. A package a tool brought is
  removed by the role that installed it, or stays.
- Discovering leftovers nobody listed. The list is the declaration.
- Removing a tool's data from backups or object storage.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-300`, removing a retired tool from
  a host.

## Impact

- `lagrange_host`: a `retired_tools` role in `priv/ansible/roles`, its
  `roles.exs` entry for the host, tenant and loop plays, a variable
  default in `host_context`, a Molecule scenario, and
  `usage-rules/hosts.md`.

## Consumers

- RESHER: `pawl.conf.sh`, whose `gate_precommit` makes a `_pawl_<run>`
  test database per run; RESHER lists pawl's directories, links and
  databases as retired when it moves to `mix lagrange.loop`.
- The Lagrange loop host: the hand files listed by
  `retire-the-loop-hosts-hand-stopgaps` become a retired-tool entry
  instead of a hand removal.

Cost: one role with one task file per kind of leftover and one guard;
one list variable.
Escape hatch: leave the list empty; the role does nothing.
