## Why

A failed `mix lagrange.upgrade` puts back `mix.exs`, `mix.lock` and
`deps/lagrange` only (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:399`,
`restore/6`), and only when `deps.update`, `deps.get` or an upgrader
fails (`:235`). The steps after the upgraders (`finish/4`, `:410`) rewrite
the host playbook, the usage_rules skills, the prewarm `mix.lock` and
`mise.toml`, then run `precommit`; when one of them fails nothing is put
back. The product is left with a moved pin and half the rewrites, and an
agent has to sort them out by hand. Agents stashed these files by hand
three times on 2026-12-04 (`## Evidence`).

## What Changes

- **A failed upgrade leaves the product's tree as it found it, and keeps
  what it wrote under a ref (`platform/FR-349`).** At its start the task
  records the working tree, untracked files included. When any step fails,
  at any point, in this run or a handed-off one, it saves the upgraded
  tree as a commit under `refs/lagrange/upgrade/<new8>`, puts every
  tracked and untracked file back as it was, removes the files the run
  added, fetches `deps/lagrange` at the old pin, and prints each restored
  path, the ref and the command that brings the upgraded tree back.

## Non-Goals

- Keeping the upgraded tree in place to fix forward: the ref keeps it,
  and one printed command brings it back.
- Ignored files other than `deps/lagrange`: `_build` and the other
  dependencies are rebuilt by the next run.
- What the steps rewrite: each keeps its own requirement
  (`platform/FR-075`, `platform/FR-108`, `deployment/FR-095`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-349`.

## Consumers

- `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`, the task
  whose failure path changes.
- Axonn, Reelsberry and RESHER, whose pin raises run it: a failed raise
  leaves their trees clean.

Cost: two `git` calls at the start and a handful at a failure.
Escape hatch: `git checkout refs/lagrange/upgrade/<new8> -- .` puts the
upgraded tree back, as the task prints it.

## Impact

- `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`: the snapshot,
  the restore in place of `restore/6`, and its call after `finish/4` and
  after a handed-off run.
- The task's `@moduledoc`.

## Metric

`files_left_by_a_failed_upgrade`: files that differ from the product's
tree before the run, after a `mix lagrange.upgrade` that exits non-zero.
Target 0.

## Evidence

Dated 2026-12-04, read on Lagrange dad52d639b.

| What | Where |
|---|---|
| The restore covers `mix.exs` and `mix.lock` and runs `deps.get` | `lagrange.upgrade.ex:399` to `:408` |
| It runs only after a failed fetch or upgrader | `lagrange.upgrade.ex:235` |
| The finish steps run and are never undone | `lagrange.upgrade.ex:410` to `:432` (playbook, skills, prebuilt, mise, precommit) |
| Files left behind | the playbook (`site.yml`, `group_vars/all/extensions.yml`, `group_vars/all/allocation.yml`), usage_rules skills, `docker/sandbox-prewarm/mix.lock` |
| Stashed by hand | three times by agents raising Axonn and Reelsberry pins on 2026-12-04 |
