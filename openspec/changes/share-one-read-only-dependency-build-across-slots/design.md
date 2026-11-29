## Context

A warm seed (`coding-loop/FR-446`) is `<warm>/<key>/` holding `deps/`, the root's `_build/test/lib/<dep>` and
`COMPLETE`, keyed by `Lagrange.Loop.Warm.key/3` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:33`): `mix.lock`,
the Elixir version, the OTP release, `MIX_ENV` and each `config/*.exs` that configures a locked dependency. The watch
builds the base's key after a base move (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1672`) in a scratch
checkout (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:425`). `Worktree.warm/3`
(`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:121`) seeds a slot whose key moved with `seed_slot/4`, which
hard-links `deps/` file by file and copies `_build/test/lib/<dep>`, then relinks Mix's `priv`/`include`/`src` links
into the slot (`testing/FR-1175`). Change `seed-each-packages-dependency-build-into-a-slot` adds per-package builds
with a package `KEY` to the seed and copies them the same way.

## Evidence

- MEASURED 2026-11-28 on dev1, read only (proposal, `## Evidence`): 94% of the ext4 root used, 18.9 GB free; 14
  Lagrange slots on 5 keys hold 4.9 GB of private dependency builds; their `deps/` share inodes with the seed (7 links
  on one file of slot 3); RESHER slot 1's `deps/` does not (1 link).
- Read in code: `seed_slot/4` copies `_build` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:275`) and links
  `deps/` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:306`); `touch/1` writes `USED` into the seed
  (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:446`); `prune/3` keeps 3 keys and drops a key after 7 unused days
  (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:24`, `:25`).
- Read in code: a coder as another account copies `_build/test` into `_build/as-USER` with `cp -Rp`
  (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:32`), because a tree another account compiled fails a
  compile with "not owner" (`deployment/FR-494`); `Slot.own_build/2` removes such trees
  (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:186`).
- Read in code: no `readonly:` key in the root `.gatehouse.exs`; the Bash guard's refusal text sends the agent to a
  Spec Change Request (`packages/gatehouse_openspec/lib/gatehouse/open_spec/protected_paths.ex:66`); the write guard for
  `Edit` and `Write` (`verification/FR-1226`, change `guard-an-agents-writes-from-the-readonly-setting`) is approved
  and unbuilt (0 of 16 tasks).
- MEASURED 2026-11-28 on dev1 (130), read only, `~/loops/_loop/slots/lagrange-8671cc63` alone (own apps = an entry
  of `_build/<env>/lib` with no `deps/<name>`): slot 3, root `_build/test/lib` 213 MB, 116 MB dependency apps and 97 MB
  own apps; root `_build/dev/lib` 217 MB, 120 MB and 97 MB; 6 `packages/*/_build/test` trees 413 MB, 320 MB
  dependency apps and 94 MB own apps; one `packages/lagrange_loop/_build/dev` 20 MB. Slot 8: root test 95 MB own
  apps, 23 package test builds 181 MB own apps, 1,216 MB dependency apps. So the own-app build a slot would copy is
  about 190 MB (slot 3) to 276 MB (slot 8) for test and about 0.1 GB more for dev, and the dependency apps (1.3
  GB in slot 8) stay links. `df` on the slots disk now: 96% used, 14.4 GB free.
- MEASURED 2026-11-28 on dev1, load 73: `cp -a` of slot 8's 110 own-app trees (272 MB) into a scratch directory
  took 15.5 s at `nice -n 19` (removed after). Relocation and Mix's digest pass over the unchanged sources were not
  measured (no mix on 130 under the lane's load rule): task 4.1 measures them.
- Read in code: elixir.ex lines 449 to 453, 85 to 94, 103 to 105, 979 and 1293 of Elixir 1.20.4
  (D7), `check_cwd` at compile.elixir.ex line 121.
- Prior art (lane shadowcopy-1125, `~/lanes/shadowcopy-1125.md`): a relocated copy of another lane's build compiled 597
  files against 2,275 in a cold shadow, 7 min 42 s at load 70 to 90; that copy was two lanes away from its tree, so a
  copy of the slot's own base commit should compile fewer. Not re-measured here.

## The brief checked against the code

| Brief point | Holds? |
|---|---|
| A store keyed as `Warm.key/3` keys | Holds, and the store already exists: it is the warm directory. This change makes it read-only and linked; it adds no second pool. Package keys are the `KEY` files of `seed-each-packages-dependency-build-into-a-slot`. |
| One directory per key with `deps/` and `_build/<env>/lib/<dep>` | Holds for the root today; for packages after that change. |
| Filled once, published by atomic rename | Partly: `COMPLETE` is written by rename, but the key directory is filled in place under a lock file (`ensure/4`). Readers never read a seed without `COMPLETE`, so it is safe; D1 keeps it and adds the read-only step after the rename. |
| Read-only, owned by the watch's account, no write bits | Does not hold today (`rw-rw-r--`, group `resher`), and `USED` is written into the key directory on every seeding. D1 moves `USED` out. Same-account agents can still `chmod`: the bits stop an accidental write, not a determined one (D3). |
| A slot copies today | Half: `deps/` is hard-linked already, `_build` is copied. |
| Hard links are unsafe | Holds, and the hazard is live now for `deps/`: an in-place write in one slot changes the seed and every slot at the key. D2 replaces the hard links. |
| ext4 has no reflinks | Holds; `cp --reflink=auto` falls back to a full copy (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:341`). |
| Protected paths already forbid agent edits to `deps/` and `mix.lock` | Does not hold: no `readonly:` key, `deps/` is git-ignored, the Bash guard is the only hook and the Edit guard is unbuilt. D3. |
| Prebuild after every main landing | Holds today for the base. Pin raises and branches with another lock are not built ahead (D4). |
| On the check host when it is idle | Not yet: no route ships a build from 178 to 130, and the key holds the Elixir and OTP versions, which must match the loop host's (not checked: the lane may run only the gate entry on 178). D4 builds on the loop host at the lowest priority first. |
| Collect a key unused for 24 h | Conflicts with `coding-loop/FR-446` (keep 3, 7 days); D5 keeps FR-446 and adds only that a key a live slot links is never collected. |
| Owner, 09:30Z: precompile at the start so a slot compiles only what it changed | Holds with two repairs: mtimes are harmless (digests decide), but the manifests' working directory and absolute paths force a full compile in a copy at another path, so the copy is relocated. D7. |
| `node_modules` keyed by `package-lock.json`; RESHER runs `npm ci` per slot | Half: `LaneNew.node_modules/3` clones the root checkout's `assets/node_modules` when there is one and runs `npm ci` only otherwise (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:300`). RESHER's is 20 MB per slot. D6. |

## Decisions

### D1. The seed is the store; sealed, relinked into itself, then read-only

After `seal/3` renames `COMPLETE` into place, `fill/4` points every link under `_build/test/lib/*/` that names the
scratch checkout at the seed's own `deps/` (the rule of `testing/FR-1175`, with the seed as the target), then removes
the write bits of every file and directory of the key (`chmod -R a-w`), leaving read and execute for the group so
every coder account reads it. `USED` becomes `<warm>/<key>.used` beside the key. `prune/3` gives the owner write on a
key's directories before removing it. A seed whose files are writable is not a fault: it is made read-only at the
next seeding (old seeds on the host).

### D2. A slot links each dependency entry

`seed_slot/4` replaces each `deps/<dep>`, `_build/test/lib/<dep>` and package `_build/test/lib/<dep>` (at the
package's key) with one symbolic link to the seed's entry; the slot's `deps/` and `lib/` stay real directories, so the
slot's own apps compile into the slot. No `relink/3` pass is needed in the slot, since the seed's links point into
the seed. `cp -Rp` of the as-USER wrapper copies the links as links, and `Slot.own_build/2` finds no file another
account owns behind them (`find` does not follow links), so a coder as another account reads the same tree.

### D3. The refusal and the private copy

The root `.gatehouse.exs` gets `readonly:` globs `deps/**`, `**/mix.lock`, `**/assets/node_modules/**` and
`**/package-lock.json` (a person's edit). The guard's message for a path under a dependency glob reads: "`<path>` is
part of the shared dependency build of key `<key>` and is read-only. To change a dependency, run `mix
lagrange.slot.own_deps`; the slot then holds a private copy." A write the guard does not see (a program, `chmod`)
meets `EACCES` from D1; an edit of `mix.lock` still reaches the commit-time `readonly` step. A runner or orchestrator
commit (pin raise, `deps.update`) is reported, not refused, as `Gatehouse.Actor` rules today.

`mix lagrange.slot.own_deps` (in the slot, any actor) copies each linked entry of the slot into the slot, writable
and owned by the caller, and writes `own <key>` to the slot's `.key`. `Worktree.warm/3` never links a slot whose key
file says `own`. At the slot's return the private entries are removed and the key file dropped, so the next loop
links again; the private copy is never published to the store.

Decided (best practice, this lane, 2026-11-28): the private copy is dropped at the slot's return. Reason: what a loop
keeps is its commits, and a changed dependency reaches the product through `mix.exs` and `mix.lock` in git (then the
next loop's key is the new lock's, built ahead by D4), never through the slot's `deps/` directory; a kept copy would
hold up to about 1.4 GB per slot on a disk that is 96% used and would start the next coder from a build nobody
can name by key. A person may still keep a slot private by not returning it.

### D4. Prebuild ahead

`Warm.refresh/4` takes a list of commits instead of one: the base, the tip of each live `loop/*` and `lane/*` branch
whose `mix.lock` blob differs from the base's (`git for-each-ref` and `ls-tree`, no checkout), and the head of each
pin-raise lane (`Lagrange.Loop.PinRaise`). It builds the missing keys one at a time under `nice -n 19` and `ionice
-c3`, the newest commit first. The check host's idle filler (change
`fill-a-check-hosts-idle-capacity-at-low-weight`) is a later route, once a build can be shipped and the toolchain
versions are proved equal.

### D5. Collection

Decided (best practice, this lane, 2026-11-28): `Warm.prune/3` keeps what `coding-loop/FR-446` says today: the 3
newest keys and a drop after 7 unused days, and this change adds no 24-hour rule. Reason: the approved behaviour is
enough for a store of about 231 MB per key (about 1.4 GB with every package), a shorter rule would rebuild keys that
a pin raise or a branch on an older lock returns to, and an approved requirement changes only by a person's approval.
One addition keeps links whole: a key that a live slot's `.key` names (or a link of a slot resolves into) is never
collected, whatever its age or rank, and the base's key never either. With `<key>.used` beside the key (D1), `prune/3`
reads that file and the slots' `.key` files; it gives the owner write on the key's directories before it removes one.

### D6. `node_modules`

A second store `<warm>/node/<key>/node_modules`, keyed by `package-lock.json`'s bytes and `node --version`, filled by
`npm ci` in a scratch `assets/` once, read-only as D1. `LaneNew.node_modules/3` links `assets/node_modules` to it when
the key is whole, else does what it does today.

### D7. Prebuilt app builds: a slot starts from a copy of the build of its base commit

The store also holds, per commit of main that the watch prebuilt (the base after every landing, and the head of a
pin-raise lane), the compiled `_build` of the product's own apps and of each umbrella package, for `MIX_ENV` test and
dev: `<warm>/builds/<commit>/<env>/<root or packages/P>/_build/<env>/lib/<own app>`, own apps only. A dependency app
in such a tree is a link to the key's build (D2), so the entry stays small. The entry is read-only like a key (D1).

A slot at base commit B is started from a private copy of `builds/B` (copied, not linked: the coder writes into it,
and the slot's own apps are what an agent changes), after its dependency links (D2) and after a relocation of the
copy (below). Its first `mix compile` or `mix test` then rebuilds the files its branch changed and their dependents,
and the modules that hold their own path. A slot whose base has no build takes the build of the nearest prebuilt
ancestor (`git merge-base --is-ancestor`, newest first) and compiles the difference, and with no ancestor prepares
cold as today. Prebuild is incremental too: the build of commit N+1 starts from a copy of the build of N and
compiles the diff, at `nice -n 19` and `ionice -c3` on the loop host, on the trigger of `coding-loop/FR-1604` (after
every main landing and every pin raise); the check host's idle filler is the later route, as in D4.

How Mix decides a file is stale in the installed Elixir 1.20.4 (read-only in
`/opt/mise/installs/elixir/1.20.4-otp-29/lib/mix/lib/mix/compilers/elixir.ex`), and what D7 does about it:

- (a) Source staleness. A source is recompiled when its size changed, or when its mtime differs from the manifest's
  and its beam is missing or its content digest differs (elixir.ex lines 449 to 453); the manifest holds size, mtime
  and a BLAKE2b digest of every source (elixir.ex line 1293). A git checkout's new mtimes therefore do not recompile an
  unchanged file: the compile hashes it and moves on. D7 restores no mtime and touches nothing, and relies on the
  digests. Restoring mtimes would be harmful: a file whose size and mtime both equal the manifest's is taken as
  unchanged without a read (elixir.ex lines 449 and 451), so a restored mtime hides an edit that keeps the size.
  Two other mtime rules cost little: `mix.exs` newer than the manifest recompiles the modules that call
  `Mix.Project` (elixir.ex lines 85 to 88), and a `mix.lock` or config file newer than the manifest makes Mix compare
  the dependency and config sets and recompile only the apps that really differ (elixir.ex lines 92 to 94 and 107
  to 141); neither forces a full compile. Erlang sources use plain mtimes (erlang.ex line 252), and the product has
  no `.erl`, `.yrl` or `.xrl` file (`git ls-files`, 0 outside `deps/`).
- (b) Absolute paths. The Elixir manifest stores the working directory (elixir.ex line 979), and a different one forces a
  full compile of the app (elixir.ex lines 103 to 105, `check_cwd`, a switch of `compile.elixir` alone, so
  `mix test` cannot turn it off). The manifest holds source paths relative to it (elixir.ex line 1390), but the Erlang
  manifests and some beams hold absolute paths (the finding of lane shadowcopy-1125: `compile.erlang` names the
  source's beams, 226 of 2,718 in-tree beams hold their checkout's path). The slot's path (`<pool>/<n>`) differs per
  slot and from the prebuild's scratch path (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:425`), so one path layout for all slots is not possible. D7
  therefore rewrites the copy: the manifests' working directory and absolute paths, the `priv` and `include` links
  (`relink/3`, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:311`), and the removal of the beams that hold the old
  path so Mix rebuilds those modules. That is `Gatehouse.BuildCopy.relocate/2` of lane shadowcopy-1125 (not on main
  yet; named in task 3.4, no `depends_on` edge). With `from:` the prebuild's scratch path and `to:` the slot.
- (c) Disk per commit: see Evidence.

### Skipped

- A store on a separate filesystem or with quotas: one directory on the same disk is enough.
- Overlay mounts: they need root or user namespaces on the loop host.

## Risks

- Mix might write into a linked dependency build on a no-op compile (a manifest stamp, `.mix/compile.lock`). Task
  1.1 proves a compile of a seeded slot writes nothing there; if Mix does write, the build stays copied for that file
  class and the change says so.
- A same-account agent can `chmod u+w` the store. D3 adds `chmod` to the guard's writing commands (`Gatehouse.OpenSpec.ProtectedPaths.Writers` has none today); the manifest check
  of `seed/2` finds a changed size and the seed is rebuilt.
- A collected key under a slot that missed its `.key` leaves dangling links: `Worktree.warm/3` seeds again a slot one of whose
  links does not resolve, before it reads the key file.
- A relocated copy that misses one absolute path makes Mix recompile that app in full in every slot, which is the cost
  today. Task 3.4's test runs a real compile of a fixture in a copy at another path and counts the files Mix
  compiles; a count above the changed files and the path-bound modules is red.
- A prebuilt app build is only as good as its base: a slot on a branch that moved config or `mix.exs` recompiles what
  Mix finds stale (D7 (a)), never more; the build of a commit that no slot takes is wasted disk (about 0.4 GB), so
  the number kept is the base's and the two before it (D5).
- Branch prebuilds cost CPU on the loop host for branches no loop takes; the list holds only live branches, newest
  first, at the lowest priority.

## Decisions taken by this lane

- D3: the private copy is dropped at the slot's return (reason in D3).
- D5: FR-446's keep-3 and 7 days stay, no 24-hour rule, a key a live slot links is never collected (reason in D5).
- Left to a person: task 0.1 confirms both and adds the `readonly:` globs to the root `.gatehouse.exs`.

## Open questions

- D7: whether the prebuild of a pin-raise lane's head is worth its CPU on 130 before the check host has an idle filler;
  task 4.1's figures decide.
