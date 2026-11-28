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
| Collect a key unused for 24 h | Conflicts with `coding-loop/FR-446` (keep 3, 7 days); D5. |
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

### D4. Prebuild ahead

`Warm.refresh/4` takes a list of commits instead of one: the base, the tip of each live `loop/*` and `lane/*` branch
whose `mix.lock` blob differs from the base's (`git for-each-ref` and `ls-tree`, no checkout), and the head of each
pin-raise lane (`Lagrange.Loop.PinRaise`). It builds the missing keys one at a time under `nice -n 19` and `ionice
-c3`, the newest commit first. The check host's idle filler (change
`fill-a-check-hosts-idle-capacity-at-low-weight`) is a later route, once a build can be shipped and the toolchain
versions are proved equal.

### D5. Collection

A key is collected when no slot's `.key` and no prebuilt commit's key names it and its `.used` is older than 24
hours, never the base's key. This replaces the keep-3 and 7-day rule of `coding-loop/FR-446` for a pool with a store;
an approved requirement changes only with the person's approval of this draft.

### D6. `node_modules`

A second store `<warm>/node/<key>/node_modules`, keyed by `package-lock.json`'s bytes and `node --version`, filled by
`npm ci` in a scratch `assets/` once, read-only as D1. `LaneNew.node_modules/3` links `assets/node_modules` to it when
the key is whole, else does what it does today.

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
- Branch prebuilds cost CPU on the loop host for branches no loop takes; the list holds only live branches, newest
  first, at the lowest priority.

## Open questions

- D3: should `own_deps` keep the private copy past the slot's return (the brief's "never linked back")? Options: (a)
  drop it at the return (recommended: it frees the disk and the next loop gets the store again); (b) keep the slot
  private until a person releases it.
- D5: 24 hours replaces 7 days and keep-3; a person confirms, or keeps keep-3 beside the 24-hour rule.
