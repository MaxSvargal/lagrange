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
  (`testing/FR-072`). The run passes `max_parallel: 2` to
  `Gatehouse.Gates.run/2`: the checks wait on one disk, and the Evidence
  shows 2 side by side beating 1, 4, 8 and every step at once.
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

### Profile (task 3.1)

MEASURED 2026-11-17 on the developer Mac (14 CPUs), `mix openspec.check --all` on the lane tree cut from `223de52c0`, MIX_ENV=test, steps one after another with the run memo (load average about 46):

| Part | Seconds |
| --- | --- |
| scenario links | 3 to 10 |
| unreserved ids (git and the remote claims) | 4.8 |
| archive binaries (a walk that read every archived file) | 4.3 |
| source hash of the check build | 3.8 to 5 |
| cited ids | 3 |
| openspec validate | 2.5 |
| status | 2.3 |
| Mix boot to the first step (floor, an empty step list) | 9.8 at load 30, 14.3 at load 53 |

File-system calls per step (list, stat, read): scenario links 4083, 5744, 4833; person files 3344 lists; `Tree.load` 1562, 608, 1411; spec refs 1443 lists; cited ids 1153 lists, twice. The disk is the limit: user time stays about 12 to 17 s while system time rises with the number of steps that read side by side.

### Before and after (task 4.1)

MEASURED 2026-11-17 on the developer Mac, `time mix openspec.check --all`, load average at the start and the end of each run:

| Tree | Load | Wall clock | `budget:` lines |
| --- | --- | --- | --- |
| base `223de52c0` | 54 to 72 | 110.6 s | none (no budgets) |
| glob refs in memory (1.1) | about 30 | 46.2 s | none (no budgets) |
| every step side by side, run memo | 51 to 57 | 79.0 s, run 61.9 s | 29 steps and the run |
| at most 4 side by side | 40 to 34 | 49.8 s | 5 steps |
| at most 8 side by side | 33 | 33.8 s | 9 lines |
| one at a time | 41 to 58 | 48.1 s, run 35.6 s | 1 step and the run |
| **at most 2 side by side** | **31 to 30** | **18.1 s** | **none** |
| at most 2 side by side | 67 | 38.1 s | 3 steps |
| at most 2 side by side | 65 to 102 | 64.9 s, run 35.4 s | 5 steps and the run |
| at most 2, file lists from git (3.4) | 91 to 79 | 82.9 s, run 34.0 s | 5 steps and the run |

At load 30 the run meets the goal: 18.1 s, no step over 5 s. With the file lists from git (3.4) the run at load 91 is 34.0 s and scenario links 11.6 s: what is left in it is reading and hashing the about 4800 source and test files it scans, not listing them. Past load 60 the disk the other loads share keeps scenario links and spec refs over their budget; the `budget:` lines say so and the statuses do not change (`gates/FR-027`).

Fixes, largest first: glob refs matched against the tracked set (D1, D2); one memo per run shared by every step's process, with a waiter woken by message rather than by polling (D3); archive binaries reads only the files git does not find text (`git ls-files --eol -c -o`), 4.3 s to 0.6 s; the rest of the verdict key read beside the run; at most 2 steps side by side.

Findings on `main` before and after are the same: only `spec bytes` warns, on `openspec/specs/coding-loop/spec.md`, `deployment/spec.md` and `verification/spec.md`, specs this change does not touch.
