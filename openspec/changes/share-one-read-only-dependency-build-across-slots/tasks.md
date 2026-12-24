## 0. Decisions (a person)

- [ ] 0.1 Confirm the two decisions of design.md (D3 the private copy is dropped at the return; D5 keep-3 and 7 days stay, a linked key is never collected), and add the `readonly:` globs of D3 to the root `.gatehouse.exs`. {no-behavior: a person's decision and edit} {tier: standard}

## 1. The read-only store and linked slots (`coding-loop/FR-1602`)

- [ ] 1.1 Test first: `coding-loop/FR-1602/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs`, over a fixture project with one path dependency `dep_a` built by real `mix compile` (no stand-in: S1 must show what Mix itself writes on a no-op compile). On the base S1 is red (the slot's `_build/test/lib/dep_a` is a copy) and S3 is red (`USED` is inside the key, the files are writable). Then seal, relink into the seed, `chmod -R a-w`, move `USED` to `<key>.used` in `Warm.fill/4` and `touch/1`, and link per entry in `seed_slot/4` (design D1, D2). Oracle: a seed that keeps hard links for `deps/` passes S1 and fails S2. {tokens: 45000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- keep `File.ln/2` for `deps/` files; S2's in-place write changes the seed.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1602/S2`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- seal without relinking the seed's `priv` links; they name the scratch.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1602/S3`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/shared_build_test.exs test/lagrange/loop/warm_seed_test.exs test/lagrange/loop/slot_test.exs` green on the 178 lane gate.
- [ ] 1.2 After 1.1 and after `seed-each-packages-dependency-build-into-a-slot` task 1.1: link each package's `_build/test/lib/<dep>` at the package's `KEY` the same way, and extend S1 with a package. Oracle: a package at another key gets no link. {after: 1.1} {tokens: 20000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- link package builds whatever the package key; the reconfigured package of S1 links a foreign build.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1602/S1`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/shared_build_test.exs test/lagrange/loop/warm_package_seed_test.exs` green on the 178 lane gate.

## 2. Refusal and private copy (`coding-loop/FR-1603`)

- [ ] 2.1 After 0.1, test first: `coding-loop/FR-1603/S1` in `packages/gatehouse_openspec/test/gatehouse/open_spec/protected_paths_hook_test.exs` (red on the base: no `readonly:` glob, and the message names a Spec Change Request). Then give the guard the dependency message of design D3 and add `chmod` to its writing commands. Oracle: the refusal of an approved spec keeps its old text. {after: 0.1} {tokens: 15000} {tier: standard}
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/protected_paths.ex` -- use the old message for a dependency path; S1 finds no `mix lagrange.slot.own_deps`.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/protected_paths_hook_test.exs` (`coding-loop/FR-1603/S1`).
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/protected_paths_hook_test.exs` green on the 178 lane gate.
- [ ] 2.2 After 1.1, test first: `coding-loop/FR-1603/S2` and `S3` in `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (red on the base: no such task). Then write `mix lagrange.slot.own_deps`, the `own` mark read by `Worktree.warm/3`, and the removal at `Slot.return`. Oracle: a slot marked `own` prepared again keeps its change. {after: 1.1} {tokens: 25000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` -- ignore the `own` mark; S2's slot is linked again and loses the change.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1603/S2`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/slot.ex` -- keep the private entries at the return; S3 finds real directories.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1603/S3`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/shared_build_test.exs` green on the 178 lane gate.

## 3. Ahead of time and collection (`coding-loop/FR-1604`), `node_modules` (`coding-loop/FR-1605`), prebuilt app builds (`coding-loop/FR-1611`)

- [ ] 3.1 After 1.1 and 0.1, test first: `coding-loop/FR-1604/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` over a fixture repository with branches and a watch tick, as `warm_seed_test.exs` does (red on the base: `refresh/4` builds only the base's key, `prune/3` drops a key a slot still links). Then make `refresh/4` take the commit list of design D4 under `nice -n 19` and `ionice -c3`, and `prune/3` the rule of D5 (keep 3 and 7 days, plus never a linked key or the base's). Oracle: a tick that builds the branch key at normal priority fails S1's priority check. {after: 1.1} {after: 0.1} {tokens: 35000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- build only the base's key; S1 prepares cold.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1604/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- collect without the linked-key and base exception; S3 removes the base's key.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1604/S3`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/shared_build_test.exs test/lagrange/loop/warm_seed_test.exs` green on the 178 lane gate.
- [ ] 3.2 After 1.1, test first: `coding-loop/FR-1605/S1` and `S2` in the same file with an `npm` stand-in that counts its runs (red on the base: `npm ci` or a clone per slot). Then the `node` store of design D6 and its link in `LaneNew.node_modules/3`. Oracle: a store keyed on the lock alone links a tree after a Node upgrade. {after: 1.1} {tokens: 25000} {tier: standard}
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex` -- clone the tree into the slot instead of linking; S1 finds a directory.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1605/S1`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/shared_build_test.exs` green on the 178 lane gate.

- [ ] 3.3 After 1.1, test first: `coding-loop/FR-1611/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` over a fixture project with two own apps (one depending on the other) and one path dependency, built by real `mix compile` in a scratch path P, then copied to a slot path Q whose sources have newer modification times (red on the base: a slot copies no app build and compiles all). Count the files Mix reports as compiling. Then store `builds/<commit>` in `Warm` and copy it in `seed_slot/4` (design D7). Oracle: a copy that sets source mtimes back to the manifest's passes S2 and fails a third check in S1 (a same-size edit is not compiled). {after: 1.1} {tokens: 40000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- restore the sources' mtimes from the manifest; S1's same-size edit is missed.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1611/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- copy the build without relocation; S2 compiles every file of the copy.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1611/S2`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/shared_build_test.exs` green on the 178 lane gate.
- [ ] 3.4 After 3.3 and after lane shadowcopy-1125 (`Gatehouse.BuildCopy.relocate/2`, not on main when this draft was written; no `depends_on` edge): relocate the slot's copy with it (the manifests' working directory and absolute paths, the beams that hold the old path), or, if the module is still not on main, write the same rewrite in `lagrange_loop` and say so. Extend `S2` with an Erlang-manifest app and a module that holds `__DIR__`. Oracle: a rewrite of the working directory alone leaves the Erlang manifest naming P and a recompile deletes P's beams. {after: 3.3} {tokens: 25000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- rewrite only the Elixir manifest's working directory; S2 finds a beam of P removed or a full compile.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1611/S2`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/shared_build_test.exs` green on the 178 lane gate.
- [ ] 3.5 After 3.3 and 3.1, test first: `coding-loop/FR-1611/S3` and `S4` in the same file over a fixture repository with three commits on one line and an unrelated root (red on the base: no ancestor choice, no incremental prebuild). Then add the nearest-ancestor choice to `Worktree.warm/3`, and the incremental prebuild after a landing to `refresh/4` (a copy of the previous build, then the compile at `nice -n 19` and `ionice -c3`, then read-only), with keep-3 and 7 days over `builds/` as in D5. Oracle: a prebuild that compiles in a fresh scratch rebuilds every file and fails S4's count. {after: 3.3} {after: 3.1} {tokens: 35000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` -- take the newest build whatever the ancestry; S3's slot at C2 copies C3's build.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1611/S3`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- prebuild in a fresh scratch with no copy of the previous build; S4 counts every file.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/shared_build_test.exs` (`coding-loop/FR-1611/S4`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/shared_build_test.exs test/lagrange/loop/warm_seed_test.exs` green on the 178 lane gate.

## 4. Figures and gates

- [ ] 4.1 After 3.5, record under this task, read only on the loop host: the slots' private dependency-build bytes (4.9 GB on 2026-11-28), the store's size with `builds/`, free disk, the preparation median by `source` (`slot`, `seed`, `cold`) before and after, and for a seeded slot the split of its preparation into copy, relocation, Mix's digest pass over the unchanged sources and the compile of the changed and path-bound files (only the copy is measured so far: 15.5 s for 272 MB at load 73). {after: 3.5} {no-behavior: a measurement} {tokens: 5000} {tier: standard}
- [ ] 4.2 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate share-one-read-only-dependency-build-across-slots --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 4.1} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
