# Later

The target of a deferred task that has no change to go to: `{later: docs/agents/later.md REASON}` (`verification/FR-10632`). When the change it came from is archived, the archive appends the task here under `## Moved from CHANGE` (`verification/FR-10633`). Take a task from here into a change, or delete it once it is done or dropped.

## Moved from clone-every-tree-copy-and-show-a-full-copy

- [ ] Converge 178 with `mix host.converge --check --host 178 --tags loop_volume`, then without `--check`, with `lagrange_loop_volume_gb` set so the ext4 root keeps 60 G free; re-measure the lane.new copy as a MEASURED row. {no-behavior: host converge; a root step} {tier: mechanical} (from clone-every-tree-copy-and-show-a-full-copy 2.1)

## Moved from block-only-what-protects-and-warn-the-rest

- [ ] Merge `tasks.md` conflicts at landing by keeping both sides. {tier: standard} (from block-only-what-protects-and-warn-the-rest 3.2)

## Moved from bound-the-package-surface-steps-memory

- [ ] {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate bound-the-package-surface-steps-memory --strict` and the precommit gate. Verify each exits 0. {tokens: 8000} {tier: gate} (from bound-the-package-surface-steps-memory 2.2)

## Moved from heal-the-loops-own-stalls

- [ ] The steward lands a hand-back whose branch merges into main and compiles through the `mix lagrange.ship` path, a `tasks.md` conflict resolved by keeping main's file and ticking the branch's `[x]` ids; the lane push check judges only the lane's diff through lane lgcheckscope-1218's `openspec.check` scope option. {tier: standard} (from heal-the-loops-own-stalls 4.1)

## Moved from land-only-a-statically-green-main

- [ ] `trainq express` runs the static steps on the merged tree of its branches before it starts the train. {tier: deep} (from land-only-a-statically-green-main 1.4)
