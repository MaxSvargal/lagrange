## Context

See proposal.md, Why. `mix openspec.check` is `Mix.Tasks.Openspec.Check`
in `ops/`, which runs `Ops.Gates.steps(:openspec_check)` through
`Gatehouse.Gates.run/2` and records a verdict keyed by the tree, a hash of
the check build, the fork commit and the actor (`testing/FR-1172`).
`Gatehouse.Gates.run/2` starts a step after the step listed before it
unless the step sets `after: []`. `Gatehouse.SourceCache` already holds
per-file scan results across runs (`fetch/4`) and per-run memos
(`memoized/1`, `once/2`) that `Gatehouse.PackageSurface` and
`Gatehouse.Complexity` use.

## Goals / Non-Goals

**Goals:** `mix openspec.check --all` in 30 s on a loaded machine, no step
over 5 s, and a warning the next time a step grows past its budget.

**Non-Goals:** changing a check's findings beyond `gates/FR-029/S2`;
failing a gate on time.

## Decisions

- **D1. Globs as regexes over the tracked set.** `SpecRefs.tracked/1`
  already holds every tracked file and each of its parent directories. A
  glob ref is compiled once to an anchored regex: `**/` matches zero or
  more directories, `**` and `*` any run of characters other than `/`,
  `?` one such character, `{a,b}` an alternation, every other character
  itself; a `*` or `?` at the start of a segment does not match a leading
  `.`, as `Path.wildcard/1` does without `match_dot: true`. The ref
  resolves when any tracked path matches. No directory is listed.
- **D2. One resolution per ref.** `findings/3` resolves the distinct refs
  and baseline rows once into a map and reads both answers from it.
- **D3. One memo per run.** `Mix.Tasks.Openspec.Check.check/3` runs the
  steps inside `Gatehouse.SourceCache.memoized/1` and wraps each step's
  run with `memoized(memo, ...)`, since `Gatehouse.Gates` runs a step in
  its own process. `Gatehouse.OpenSpec.Tree.load/2`,
  `ScenarioLinks.definitions/3` and `SpecRefs.tracked/1` go through
  `SourceCache.once/2` keyed by root and settings, so the first check that
  asks computes them and the rest share the result; 23 modules call
  `Tree.load/2`, about 15 of them `openspec_check` steps of 1 to 3 s each.
  Outside a memoized run each computes as today.
- **D4. Read-only checks side by side.** Each `spec_check` step of
  `Ops.Gates.list(:openspec_check)` reads files and writes nothing, so it
  takes `after: []`. Steps that call a Mix task in this VM (`ash sync`,
  `evidence`, `gates.check`, `tier table`, `docs.rules`) keep their order
  among themselves: `Mix.Task.run/2` shares one task server. Each step's
  output is already prefixed with its name when steps run together
  (`testing/FR-072`).
- **D5. Budgets as step data.** `Gatehouse.Step` gains `budget_s`
  (`nil`: none) and `Gatehouse.Gates.run/2` a `budget_s:` option.
  `counted/3` compares the measured seconds after the step ends and prints
  the `budget:` line through `Mix.shell().info/1` in yellow; `report/2`
  prints the run's line from the results' first start and last end. The
  status does not change, so `report/2` still raises only on a failure.
  `Ops.Gates` sets `budget_s: 5` on every `openspec_check` step and the
  task passes `budget_s: 30`.
- **D6. Profile, then fix what dominates.** Task 3.1 times each step over
  2 s and the phases outside the steps: Mix boot, `deps.loadpaths` and the
  compile check, `gatehouse.openspec.schemas`, `Gates.tree_hash/1`, the
  beam hash of `source/1` and `Gatehouse.Base.fork/2`. The profile goes
  to this design's Evidence, and task 3.3 fixes the parts that keep a
  step over 5 s or the run over 30 s, each with the same findings before
  and after on `main`.

## Edge cases

- **A tree edited during a run:** the memo assumes files do not change
  while a run lasts (`SourceCache.memoized/1`); the verdict is already
  dropped when the tree hash moved (`testing/FR-1172`).
- **A glob naming a directory:** tracked parents are in the set, so
  `packages/*/lib/` matches as `Path.wildcard/1` matches a directory.
- **An untracked glob target:** names nothing now (`gates/FR-029/S2`); a
  spec that meant a build output takes a baseline row, as a plain path
  does.
- **A slow machine:** a budget line is a warning, never a red gate.
- **Two steps writing one cache file:** `SourceCache.save/0` from steps
  side by side; task 3.2 checks it writes atomically or serialises it.

## Reuse record

- `Gatehouse.SourceCache` `memoized/1`, `once/2` and `fetch/4` for the
  per-run and cross-run caches.
- `Gatehouse.Gates` side-by-side scheduling (`after: []`,
  `testing/FR-072`) and the measured `seconds` of `Gatehouse.Result`.
- `SpecRefs.tracked/1`, the `git ls-files` set the check already reads.
- Candidate not taken: `:filelib.wildcard/2` over a fake file module; it
  still walks per segment and needs a file-server shim.

## Risks / Trade-offs

- [Glob semantics drift from `Path.wildcard/1`] -> `gates/FR-029/S1` to
  `S3` and a comparison over the 34 glob refs of `main`, which must
  resolve the same.
- [The boot alone exceeds 30 s under load] -> task 3.3 measures it first;
  if a no-op compile check cannot fit, that is an SCR with the numbers.

## Evidence

Filled by task 3.1.
