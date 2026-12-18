## Evidence

- Class 1: `~/manual/resume.log` on 178: `File.CopyError) could not copy from
  ".../slots/resher-e2d10ba6/8/deps/phoenix/installer/templates/phx_web/components/core_components.ex.eex"
  to ".../deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex": not owner`.
  `File.cp!` sets the copy's mode, which only the owner may do; group write
  does not help. `Slot.switch/4` repaired `_build` only (`own_build/2`).
- Class 2: `lanes/lgoverflow-1218/_build/as-dev3bel/test/lib/*/priv` held
  `../../../../deps/X/priv`, copied from `_build/test` with no `.seeded-*`
  file beside them, so a copy no turn script made; the script repointed links
  only right after its own copy, so a kept or foreign-made root kept them.
- Class 3: `resher/.git/worktrees/rsmainclean-1218/FETCH_HEAD` and
  `gatehouse-commit.log.step` were dev3bel's, 0644. `core.sharedRepository`
  does not cover `FETCH_HEAD` (checked with git 2.43 on 178), so the writer's
  umask must be 002.
- Class 4: `Watch.commit_refusal/2` refused `approve` in a marked root
  (`coding-loop/FR-2768`); `priority` already commits in a temporary worktree.
- Class 5: `~/.config/lagrange/loop_host.exs.bak-1218` held `slots: 8`. The
  template writes `lagrange_loop_owner.slots` verbatim and no loop code writes
  the profile, so the row held 8 at the last converge or the file was edited
  by hand; the inventory was not readable from the lane's account, so which
  of the two is open. The status line makes the next drift visible.

## Decisions

- Class 1 copies in place (`cp -p` then `mv`) through the group-writable
  directory: the runner has no `chown`. A file it cannot replace is logged.
- Class 4 keeps the refusal when the base names no remote, so
  `coding-loop/FR-2768/S1` stays as it is.
