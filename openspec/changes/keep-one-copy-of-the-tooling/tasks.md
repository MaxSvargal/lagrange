## 1. Sort

- [ ] 1.1 List each task and shared file with its deps and verdict from D1 and D2; verify by a table saved in this change.
  Note: the verdicts for axonn's `apps/axonn/dev/` are design D1 of `move-the-openspec-process-tasks-into-gatehouse-openspec`, which also corrects four D2 rows (its D2); the `ops/lib` files are still to list here.
- [ ] 1.2 Read each of the 14 diffs and record which side's lines survive; verify by the same table; oracle: a line only Axonn has that fixes a bug is named.

## 2. Move

- [ ] 2.1 Move the `openspec.*` group to `gatehouse_openspec`, with tests; verify `mix test` there and the tasks running in Lagrange.
- [ ] 2.2 {person: person/001-on-a-machine-with-the-axonn-source.md} Move the `lint`, `docs` and `migrations` group to `gatehouse`, with tests; verify `mix test` there and `mix precommit` in Lagrange. The `ops/lib` tools move under `move-the-suite-ledgers-into-gatehouse` (SCR-002). A person's task: the loop host holds no Axonn source to move from.
- [ ] 2.3 Done when `move-the-gate-engines-into-gatehouse` has archived, which splits and moves the shared `lib` files (SCR-002); verify that change's task 4.2 is checked. Oracle: `git grep -l 'defmodule Ops\.' -- ops/lib` lists none of the 14 files.
- [ ] 2.4 Done when `flag-a-product-copy-of-the-framework` task 2.1 is checked, which adds the copy gate (SCR-002); verify `testing/FR-927/S1` and `S2` in `test/gatehouse/product_ops_test.exs`, and that Reelsberry passes unchanged. {tier: standard}

## 3. Deploy

- [ ] 3.1 Add hooks to `host.deploy`; verify `deployment/FR-124/S1` and `S2`.

## 4. Axonn

- [ ] 4.1 Take the pin, delete its copies, and remove its hand-rolled hook and merge-driver install; verify `mix prepush` in Axonn and `mix gatehouse.githooks --check`.
- [ ] 4.2 Delete the byte-identical data copies the package now ships; verify `mix prepush` in Axonn.
- [ ] 4.3 Move its deploy changes other than `--gateway` to hooks; verify a dry run on a staging host or, failing that, a side-by-side trace of commands, and take the first production deploy only on its owner's go-ahead. Oracle: no hook names `gateway`, and the trace runs no gateway command.
