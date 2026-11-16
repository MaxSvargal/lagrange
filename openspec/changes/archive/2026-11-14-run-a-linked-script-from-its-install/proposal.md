## Why

The `toolchain` role links each pinned executable into `/usr/local/bin`
(`deployment/FR-248`). mise's node install ships `bin/npm` as a bash
script that finds npm by the directory it runs from, so through the link
it looks under `/usr/local/lib/node_modules` and fails: `npm ci` fails
for every loop account, and a product's end-to-end step cannot install
its browser tests. The read-back compares only where each link resolves,
so the converge reports green.

## What Changes

- An executable that is a script (a regular file starting with `#!`)
  gets a two-line wrapper in the link directory that runs it by its
  install path; a binary or a link keeps the link. A link an earlier
  converge left to a script becomes a wrapper.
- The resolution read-back follows a wrapper to its install, and a new
  read-back runs `node`, `npm`, `npx`, `elixir`, `mix` and `erl` as each
  account under a bare environment and fails the converge naming the
  account and the executable when one exits non-zero.
- `deployment` gains `deployment/FR-351`.

## Capabilities

### New Capabilities

### Modified Capabilities
- `deployment`: adds `deployment/FR-351`, a linked script runs from its install.

## Non-Goals

- No version comparison against the pin; `deployment/FR-248/S1` and the
  host probe own that.
- No change to how mise installs a tool or to the link directory.
- No wrapper for a script that is itself a link: the target it resolves
  to finds its siblings already.

## Impact

- `packages/lagrange_host/priv/ansible/roles/toolchain/tasks/links.yml`
  and `packages/lagrange_host/test/toolchain_backends_test.exs`.
- A loop host's next converge rewrites `/usr/local/bin/npm`, `npx`,
  `mix`, `elixir`, `erl` and the other scripts as wrappers once.

## Consumers

- `packages/lagrange_host/lib/lagrange_host/playbook.ex`: the loop play
  turns `lagrange_toolchain_link` on, so every loop account's
  non-interactive command runs the pinned `npm`.
- RESHER: its loop host's end-to-end step runs `npm ci` in `assets/`
  as each account.

Cost: one copy task and one read-back task in the role.
Escape hatch: `lagrange_toolchain_link: false` leaves the link
directory alone.
