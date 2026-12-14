## Context

The driver after the approved splits still holds the landing and base merge, by the tables in `split-the-runner-by-responsibility/proposal.md` and `finish-the-runner-split-and-hold-its-state-in-one-struct/design.md`. This change follows their pattern: move without changing, delegates where a caller outside the module needs one, no test edits for the moved code.

## Evidence (MEASURED 2026-12-09)

| Section of `packages/lagrange_loop/lib/lagrange/loop/runner.ex` | Lines | Target |
|---|---|---|
| `land/3` to `push_mode/…` (`:1220` to `:1384`) | about 165 | `Runner.Landing` |
| `unpushed/…`, `push/2` (`:1473` to `:1505`) | about 30 | `Runner.Landing` |
| `run_switched/…` to `park_on_base/…` (`:1634` to `:1890`) | about 255 | `Runner.BaseMerge` |

Lines move with the earlier splits, so task 1.1 measures again on the tree it starts from.

## Decisions

- **D1. Two modules, not one.** The landing pushes a finished change. The base merge brings a moved base into a lane before its work goes on. They share no helper except `park/…`, which stays on `Runner.Transition`.
- **D2. The run struct in, the run struct out.** Both modules take `%Runner.State{}` and return it with an outcome, as `Runner.Turn` does. A seam test builds the struct with `State.loop/…` and a git fixture root.
- **D3. Stand compatibility.** `Lagrange.Loop.Stand.World` calls `Runner.run/…` and `Watch.tick/2` and their options only. No entry point or option changes, so the stand draft needs no edit.

## Risks / Trade-offs

- [A move breaks a private call another section still makes] -> `mix compile --warnings-as-errors` and the full package suite with unchanged counts (task 1.1).
- [Line numbers here are stale by the time the change starts] -> the task moves by function name, and 1.1 re-measures.
