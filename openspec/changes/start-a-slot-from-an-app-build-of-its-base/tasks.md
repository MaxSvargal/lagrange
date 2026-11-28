## 1. The store and the copy (`coding-loop/FR-1638`, `coding-loop/FR-1639`)

- [ ] 1.1 Test first: `coding-loop/FR-1638/S1`, `S2` and `coding-loop/FR-1639/S1` in `packages/lagrange_loop/test/lagrange/loop/app_build_test.exs`, over a fixture repository with a root project and one package, built by real `mix compile` (no stand-in: the point is what Mix itself decides). Red on the base: the slot compiles every own app. Then fill `<warm>/<key>/apps/<sha>/` in `Warm`, copy it in `seed_slot/4` with times kept and links repointed, and resolve the working directory by design D2: first write the test with a slot at another path, see whether `--no-check-cwd` in the prepare compile suffices (b), else rewrite the manifest (a). Oracle: a copy with fresh mtimes everywhere passes; a copy with another `cwd` and no rewrite fails `S1`. {tokens: 60000}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- copy without repointing or rewriting the manifest `cwd`; S1 finds a compile of every source.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/app_build_test.exs` (`coding-loop/FR-1639/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- take the oldest whole sha instead of the newest ancestor; S2 compiles more than the diff.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/app_build_test.exs` (`coding-loop/FR-1638/S2`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/app_build_test.exs test/lagrange/loop/warm_seed_test.exs` green on the 178 lane gate.
- [ ] 1.2 After 1.1, test first: `coding-loop/FR-1639/S2` (red on the base: no store, no version check). Then drop a store whose manifest version, Elixir, OTP or key differs, and leave the app out of the copy. Oracle: a store of the right version still copies. {after: 1.1} {tokens: 20000}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- skip the version check; S2 copies a manifest Mix reads as the default and compiles everything with no `stale` record.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/app_build_test.exs` (`coding-loop/FR-1639/S2`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/app_build_test.exs` green on the 178 lane gate.

## 2. Record and collection (`coding-loop/FR-1640`)

- [ ] 2.1 After 1.1, test first: `coding-loop/FR-1640/S1` and `S2` in the same file (red on the base: no `apps:` field, no store to prune). Then add `apps:` to the `prepared` event in `Worktree.warm/3` and keep 2 shas in `Warm.prune/3`. Oracle: a pool without `warm:` records no `apps:`. {after: 1.1} {tokens: 25000}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- keep every sha; S2 finds three.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/app_build_test.exs` (`coding-loop/FR-1640/S2`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/app_build_test.exs test/lagrange/loop/warm_seed_test.exs` green on the 178 lane gate.

## 3. Figures and gates

- [ ] 3.1 After 2.1 and after the watch has built a store on the loop host, record under this task, read only on the loop host: the median Lagrange preparation by `source` and `apps` over one day (834 s on 2026-11-28 before), the store's size per sha, and free disk. State the median against 300 s; if over, name the remaining time by step. {after: 2.1} {no-behavior: a measurement recorded in this file}
- [ ] 3.2 After 3.1, run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate start-a-slot-from-an-app-build-of-its-base --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 3.1} {no-behavior: gates}
