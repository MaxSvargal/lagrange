## Context

See proposal.md - Why. `Gatehouse.Sobelow.run/2` scans each project
under `sobelow: [projects:]` with one `mix sobelow --root <dir>` from
the repository root, side by side through
`Gatehouse.Tests.Lanes.side_by_side/3`, and judges findings at medium
confidence or above against the project's `.sobelow-skips.tsv`
(`testing/FR-946`). `Gatehouse.Gates` runs a step whole unless it
declares `paths:` or a `scope:`; a `scope:` asks the project's planner
(`Ops.DiffScope` in Lagrange, `Gatehouse.Planner.Whole` when none is
set). `precommit` passes the changed paths; `prepush` and
`precommit --all` pass none, so every step runs whole.

The agent's `precommit` runs after the commit, from the plugin's
`background-gate.sh` and `gate-worker.sh`; the next commit is refused
while that verdict is red. A finding caught there costs one `--amend`;
caught at `prepush`, it costs a lane hand-back.

## Measurements

MEASURED 2026-11-06 on the owner's machine (14 cores), worktree
`lane/sobelow` at `3cb84c43c`, warm `MIX_ENV=test` build, Sobelow
0.15.0, load average 33 to 60 throughout (other lanes were running).
Each figure is wall time, median of 3.

| Run | Wall |
| --- | --- |
| `mix gatehouse.step sobelow`, all 25 Lagrange projects | 118.67 s (116.67, 118.67, 121.25) |
| `mix help sobelow` (Mix start-up with the project loaded) | 1.45 s |
| one project, `packages/gatehouse` | 7.90 s |
| one project, `packages/lagrange_engine` | 5.20 s |
| one project, `packages/lagrange_web_kit` | 6.12 s |
| one project, `packages/lagrange_kernel` | 6.10 s |
| 2 of those projects side by side | 12.03 s |
| 4 of those projects side by side | 12.43 s |
| Axonn `apps/axonn` (at `2e15f0fe8`) | 4.94 s |
| Axonn `apps/axonn_web` | 7.09 s |
| Axonn `apps/axonn_admin` | 3.79 s |
| Reelsberry `apps/reelsberry` (at `d44c8ec`) | 6.19 s |
| Reelsberry `apps/reelsberry_web` | 5.22 s |

A single scan is `mix sobelow --format json --threshold medium --root
<dir>`, the command the step runs. The product scans ran from the
Lagrange worktree with an absolute `--root`, so neither product
checkout was written to. Findings at medium confidence or above:
`apps/axonn` 1 (its skip file covers it), `apps/axonn_web` 9,
`apps/axonn_admin` 0, `apps/reelsberry` 0, `apps/reelsberry_web` 1.
Lagrange's 25 projects pass.

The budget is the 45 s median for the commit-time gate that
`run-fewer-quieter-gates-within-a-budget` sets (its "Metric"). A whole
scan alone is 2.6 times that. A scan of up to 4 changed projects is
about 12.4 s, 28% of it. Record: `docs/measurements/2026.md`, "From
gates.md".

## Decisions

### D1. The step plans itself

`Gatehouse.Step` gains `plan:`, a function from the changed paths to
`:skip`, `{:run, argv}` or `{:warn, text}`. `Gatehouse.Planner.plan/3`
calls it before it looks at `paths:` or `scope:`, and
`Gatehouse.Gates` turns `{:warn, text}` into a `warned` result without
running the step. `Gatehouse.Steps.step(:sobelow)` sets
`plan: &Gatehouse.Sobelow.plan/1`. Every repository on Gatehouse then
scans by the diff, whatever its planner.

Alternative: `scope: "sobelow"`, answered by each project's planner,
as `ash_codegen` is. Rejected: Axonn and Lagrange would each add the
same clause, and a product with no planner would scan every project on
every commit.

### D2. Which paths change a project

`plan/1` reads the projects as `run/2` does and counts a project
changed when a changed path lies under its directory, outside `test/`,
`deps/` and `_build/`. That covers `lib/`, `config/`, `priv/`,
templates, `mix.exs` and `.sobelow-skips.tsv`, which are what Sobelow
reads or the step judges against. A product whose project is `.`
counts every changed path outside those three directories. A change
to the root `mix.lock` (a Sobelow upgrade) or to `.gatehouse.exs` scans
nothing at precommit; `prepush` scans everything.

### D3. The cap defers, never skips silently

Above `precommit_cap:` (4 when unset), `plan/1` returns `{:warn, text}`
naming each changed project and `mix prepush`. A sweeping diff across
many packages is a refactor that reaches `prepush` before it lands,
and a warned step is printed in the summary and in the ledger, so the
deferral is visible. The cap is 4 because 2 and 4 projects measured
the same 12 s side by side on 14 cores; a product with more cores or
fewer projects raises it, and `0` defers every scan.

Alternative: scan every changed project however many. Rejected: 25
projects is the 118.67 s whole scan, over the budget by itself.

### D4. The projects reach `run/2` as `--project` arguments

`plan/1` answers `{:run, ["--project", dir, ...]}`. `run/2` takes each
`--project` value out of `argv`, keeps the configured projects whose
directory it names, and passes the remaining arguments to `mix
sobelow` as today. An argv with no `--project` scans every project, so
`prepush` and `mix gatehouse.step sobelow` are unchanged.

### D5. Lagrange moves the step, products add it

`Ops.Gates.list(:prepush)` stops appending `Gatehouse.Steps.step(:sobelow)`
and `checks/0` holds it, so both lists carry it once. The generated
product gets `sobelow` as a dev and test dependency and the step in
both lists of `priv/base/.gatehouse.exs`, after `encapsulated
libraries` and before `quarantine`. `verification/FR-066` already
omits the `encapsulated libraries` step the template runs; the
modified text names it so the requirement matches the template again.

Alternative: make `sobelow` a dependency of `gatehouse`. Rejected: it
would land in the lock of every repository on Gatehouse, including
those with no web code to scan.

## Reuse record

- `Gatehouse.Sobelow.run/2`, `review/3` and the skip table: unchanged;
  `plan/1` reuses its project reader.
- `Gatehouse.Tests.Lanes.side_by_side/3`: runs the scans of the chosen
  projects, as it runs all of them now.
- `Gatehouse.Planner.captures/2` and `run_on/1`: shape the answer.
- `Gatehouse.ChangedFiles.list/1`: the changed paths `Gatehouse.Gates`
  already reads for scoped steps.
- `Ops.DiffScope`: considered and not extended (D1).
- `Gatehouse.Report` and the ledger: carry the `warned` result of D3.

## Enforcement

`gates/FR-006/S1` to `S5` in `packages/gatehouse` hold the plan and the
cap; `S6` in `ops` holds Lagrange's lists; `verification/FR-066/S2` in
`packages/lagrange_gen` holds the template. `mix gates.check` keeps
`docs/agents/gates.md` in step with the lists.

## Risks / Trade-offs

- [A product's first precommit with the step fails on old findings]
  → Its Consumers line says to fix or skip them first; a product that
  is not ready leaves the step out of `precommit` until then.
- [The measured load was high] → The figures are upper bounds for an
  idle machine. Task 1.4 measures `mix precommit` with and without the
  step and lowers the cap if the step's share passes 13 s.
- [A change outside every project, such as a root `config/` file Sobelow
  reads for its config checks] → In Lagrange no project's root is the
  repository root, so no project reads root `config/`; `prepush` scans
  it anyway.
