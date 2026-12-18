## Why

On gate@178 on 2026-12-18 the orchestrator fixed five things by hand
(lane lgperms-1218; see design.md, Evidence):

1. Slot prepares of RESHER failed "could not compile dependency :phoenix ...
   File.CopyError ... not owner": 14060 `deps/` files in slots 1, 5-9 and 15
   belonged to dev1bel and dev3bel (`~/manual/resume.log`).
2. `_build/as-dev3bel/test/lib/localize/priv -> ../../../../deps/localize/priv`
   resolved to `_build/deps`, one level short, and commit hooks failed to compile.
3. A lane account's `git fetch` left `FETCH_HEAD` 0644 in the watch's
   `.git/worktrees/NAME`, so the orchestrator's fetch there as gate failed
   "Permission denied"; another fetch failed "dubious ownership".
4. `mix lagrange.loop approve CHANGE --by orchestrator` refused in the watch
   root, and the orchestrator prepared a work checkout by hand.
5. The host profile held `slots: 8` while the inventory row said 12, and no
   status showed it.

## What Changes

- The slot prepare replaces each `deps/` file another account owns with its
  own copy, contents, mode and times kept (`coding-loop/FR-10190`).
- Before each turn as a pool account, every link of the account's build root
  that resolves to nothing is pointed at the worktree's own target, a kept
  root included (`coding-loop/FR-10191`).
- `lagrange-as` runs every command with umask 002 and git trusting every
  repository (`coding-loop/FR-10192`).
- `approve` in a watch's root makes its commit in a detached checkout of the
  remote's fetched base, pushes it as `coding-loop/FR-730` does and removes
  the checkout (`coding-loop/FR-10193`), in place of the refusal of
  `coding-loop/FR-2768` for approve.
- The host profile records the row's `slots` as `# inventory slots: N`, and
  `status` names both values when they differ (`coding-loop/FR-10194`).

## Impact

`packages/lagrange_loop` (slot, agent CLI script, host profile, the
`lagrange.loop` task) and `packages/lagrange_host` (role toolchain's
`lagrange-as`, role loop_host's profile template). The role changes reach a
host at its next converge.
