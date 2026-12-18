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

## Forward review

### Related changes

`requeue-a-gate-the-harness-failed` (`coding-loop/FR-10179`) gives loop units
umask 0002 and shares seeds; this change covers the files of other accounts
already in a slot, the turn's build root and `lagrange-as`. Lane
lgprivlink-1218 relinks `_build/*/lib/*/priv` of a slot in `worktree.ex`; this
change touches the per-account root `_build/as-USER` only. No file of lanes
lgauto-1218, lgoverflow-1218 or lgstaticland-1218 is touched.

### Options

Two-way door: each class is undone by a revert. Class 1: `chown` needs root, refusing the slot
stops the loop; a copy in place keeps the warm build. Class 2: moving the root
to the depth of `_build` would leave `git clean` and `own_build/2` to change;
repointing dangling links keeps the layout. Class 4: a refusal (today) needs a
person; the temporary checkout reuses the `coding-loop/FR-730` push.

### Load and time budget

Class 1: one `find` over `deps/` per slot prepare, a copy only for a foreign
file (14060 once on 178, none after). Class 2: one `find -type l` per turn over
the root. Class 4: one fetch and one worktree per approval.

### Complexity

One function in `Slot`, a moved loop in the turn script, two shell lines in
`lagrange-as`, one function in `HostProfile`, one in the `lagrange.loop` task.

### Resource bounds

Each `find` walks one slot's `deps/` or one build root; the copies are
bounded by the files another account owns.

### Recursion and re-entry

A replaced file is this account's, so the next prepare skips it. A repointed
link resolves, so the next turn skips it. A failed approval removes its
checkout in `after`.

### Failure and degraded mode

A deps file in a directory this account cannot write stays and is logged; the
compile then fails as before. A link with no counterpart in the worktree
stays. A failed push keeps the commit on the local `approve/<sha8>` branch.

### Security and tenancy

`safe.directory=*` holds only for commands `lagrange-as` runs as pool
accounts of one host, the same trust a turn already has (`coding-loop/FR-240`).
No tenant data is touched.

### Public interface

`Lagrange.Loop.Slot.own_deps/2`, `Lagrange.Loop.HostProfile.slots_drift/1`
(internal tier); the `# inventory slots:` line of the host profile.

### Observability

A warning per slot naming the deps files kept; a `Slots:` line in `status`.

### Second and third step

`mix lagrange.loop status --json` could carry the drift; the slot prepare
could return the kept files as a `worktree_failed` reason
(`coding-loop/FR-1599`).
