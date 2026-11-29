## Context

The platform's tests are many and fast: 1749 test files in `packages/*/test`. Most drive real files, git or Postgres. The tool the loop depends on most, Mix, is almost always a stand-in in `packages/lagrange_loop`. The warm seed failures all sit in Mix's own decisions: which apps a build holds, when it recompiles, and which absolute paths it keeps.

## Evidence

1. Census of `packages/lagrange_loop/test` on main `8878b5c55`, 2026-11-29, by grep over the test files: 255 test files. 85 pass a command stand-in (`cmd: fn`, `run: fn`, `cmd: mix(...)`, the word "stand-in" or a fake binary). 57 call `File.chmod!` to write an executable. About 200 use `LoopCase.repo!/3` or `World.new/3`, which run real git. 3 run real `mix`: `prepared_event_test.exs`, `pin_raise_test.exs` and `rehearsal_scratch_mix_test.exs`.
2. Whole tree, same date, same grep classification by file: 86 files (623 tests) inject a boundary stand-in only, 34 files (261 tests) do both, 634 files (3112 tests) drive real git, mix or a database only, and 976 files (4452 tests) do neither, such as pure functions or rendering. The `lagrange_loop` row: 240 tests inject only, 27 both, 106 real only, 842 neither.
3. The files that name `Lagrange.Loop.Warm`: 2, and both inject the mix stand-in. Those naming `Lagrange.Loop.Runner` (12 files), `Gatehouse.Tests.Lanes` (35) and `Lagrange.Loop.Worktree` (12) run real `mix` in 0 files.
4. `packages/lagrange_loop/lib/lagrange/loop/warm.ex:225`: `names = File.ls!(deps)`; `keep_libs/3` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:250`) copies `_build/<env>/lib/<name>` only for those names. On 130, `_loop/warm/f09ffad529.../deps` has 142 entries and `_build/test/lib` 140. Of the 25 directories under `deps/lagrange/packages/`, 0 are in `_build/test/lib`.
5. `_loop/slots/resher-95382337/2/_build/test/lib` on 130, 2026-11-29: `jason/ebin` mtime 08:47Z (the seed copy). `gatehouse/ebin` 08:51Z, `lagrange_kernel/ebin` 08:56Z. Slots 3 and 5 match within a minute. The slots compiled the Lagrange packages after the seed copy.
6. The lane shadowcopy-1125 (dev1 `~/lanes/shadowcopy-1125.md`) is the one attempt that ran real Mix on a copied build. It found that Mix's `compile.elixir` manifest stores the working directory and forces a full compile in a copy: 597 of 2275 files, 7 min 42 s. It fixed the commit gate's shadow only. The warm slot copy kept that fault, and the lane lgappwarm-1128 measured that `File.cp_r!` keeps no mtimes.

## Goals / Non-Goals

Goals: a test that would have been red on the host's real layout before the fix, and that stays in the gate's selection. Non-goals: the proposal's.

## Decisions

- **D1. Mark the boundary, then forbid replacing it.** `@moduletag real_boundary: :mix` (or `:git`, `:files`, `:postgres`, `:process`) names what the test must drive for real. The tick check reads the `Caught-by:` file: the tag must be present, and for `:mix` the file must not pass `cmd:` or `run:`, nor write a file named `mix` with `File.chmod!`. It is a text check, cheap and explainable, in the same place that already reads `Caught-by:` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane.ex:21`).
- **D2. Capture the incident's shape, not its data.** The fixture comes from a listing taken on the host: relative directory layout to depth 4 under the broken root, the dependency kinds in `mix.lock` (hex, git, path), the `deps_path` and path-dependency relations, and the absolute-path relation between the source and the copy. The capture lives beside the test under `test/fixtures/incidents/DATE-SLUG/`. Secrets and file contents stay on the host.
- **D3. Never selected away.** `real_boundary` tests are slower (real Mix compiles a tiny project in about 10 to 30 s on 178). `Gatehouse.Tests.Lanes` keeps them whenever their package is in the diff's closure, and the nightly proof runs them all.
- **D4. The warm golden test (`testing/FR-1618`).** The tiny project gives the seed builder the RESHER shape in four modules. The golden file lists the kept apps in sorted order: `a`, `b`, `c`. The second `mix compile` in the slot must print no `Compiling` line for `a`, `b` or `c`, and leave their beams' mtimes unchanged. The slot sits at a different absolute path from the source, as on the host.

## Risks / Trade-offs

- [Slower tests] -> only incident fixes need one, and one per incident is enough.
- [A test that drives real Mix but misses the incident's shape] -> the reviewer checks the fixture against the captured listing named in `## Incident`. It is a review rule, not a check.
