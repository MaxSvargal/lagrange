## Context

`Land.land/5` already pushes when given `push: true`: it checks that
`origin` is a mirror on this machine, follows the fetched base, merges,
grades and pushes leased on the old base
(`packages/lagrange_loop/lib/lagrange/loop/land.ex:37`). The runner's
code landing passes `push: green?` with `green? = config[:push] == true
and base == "main"` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:779`).
`PlanRun.land/8` passes neither
(`packages/lagrange_loop/lib/lagrange/loop/plan_run.ex:192`).

## Evidence

- MEASURED 2026-11-25 on lane simfix-1125: a world of
  `Lagrange.Loop.Test.World` with `push: true`, `plan_approval: :auto`
  and an approved unplanned change; after one watch tick the loop clone's
  `main` was the plan's merge `6f427db` with parents `e109c78` (the
  mirror's `main`) and `f5216c9` ("Approve c"), the mirror's `main` stayed
  `e109c78`, and `plan_landed` held no `pushed` key.
- `coding-loop/FR-307/S1` fails at tick 1 on "no clone holds a local
  commit on main" for the same reason.

## Goals / Non-Goals

**Goals:** a plan landing under `push: true` reaches the mirror at once,
by the code landing's own path.

**Non-Goals:** a new push path; changing `keep/6`.

## Decisions

### D1. Reuse the code landing's rule

`green? = config[:push] == true and Land.branch_of(root, loop.base) ==
"main"`, passed to `Land.land` as `push: green?`, recorded as `pushed`.
Alternative: push after the landing with `git push origin main`, as the
runner's `push/2` fallback does. Rejected: the lease and the follow of
`Land.land` are what keep a moved mirror from being overwritten.

## Reuse record

- `Lagrange.Loop.Land.land/5` with `push:`: adopted unchanged.
- `Lagrange.Loop.Runner` `green?` rule: adopted, same expression.

## Risks / Trade-offs

- [A refused push now parks a plan that used to land locally] → the run
  ends `waiting` with `plan_not_landed` naming the push, and the next
  tick retries from the moved mirror, as a code landing does.

## Migration Plan

None; the next plan landing pushes.
