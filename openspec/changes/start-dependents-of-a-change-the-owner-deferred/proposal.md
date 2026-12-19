## Why

Dependents wait for days on a change the owner deferred by scope. On 2026-12-19 a product had 14 changes waiting on its changes 107 and 108 (1C parity goldens), which the owner deferred to v3 on 2026-12-10 with a person `hold:`. A `depends_on` edge is met only when the dependency's tasks are done (`verification/FR-1293`, read by `packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex:185`), so a deferral by hold blocks every dependent, while the work they need from it is, for most tasks, none.

## Evidence

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex`, `graph/3` on base `42881d27a8`: every edge whose verdict is unmet is in `unmet`, whatever holds the dependency; `state/4` makes the dependent `:waiting` and the watch never starts it.
- `packages/lagrange_loop/lib/lagrange/loop/file_hold.ex`: a `hold:` is free text with `hold_by:`; nothing tells a scope deferral from a fault or a review.

## What Changes

- **A hold has a kind (`verification/FR-10634`).** `.openspec.yaml` may set `hold_kind:`; `scope` is a deferral by scope. A hold with no `hold_kind:` is of kind `scope` when its text says "deferred to v", "not needed for release", "отложено владельцем" or "не нужно для релиза".
- **A person's scope hold does not hold its dependents (`verification/FR-10634`).** The roadmap leaves an unmet edge to such a change out of the dependent's unmet dependencies and gives it under `starts_without` with the hold; the dependent's tasks that name the held change (`{after: X}`, `{needs: X}` or its id) stay held with the reason "is deferred by the owner, HOLD". A hold of another kind, or set by the orchestrator, keeps holding.
- **The watch records it once per dependent (`coding-loop/FR-10464`).** One inbox item per dependent, keyed `starts_without:CHANGE`, reads "starts without X: X deferred by the owner, HOLD", and closes when the hold goes.

## Impact

- `verification`: `verification/FR-10634`, beside `verification/FR-1293`, `verification/FR-9123` and `verification/FR-9168`.
- `coding-loop`: `coding-loop/FR-10464`, beside `coding-loop/FR-427` and `coding-loop/FR-10010`.
- Code: `Gatehouse.OpenSpec.Roadmap`, `Gatehouse.OpenSpec.Status` (the `hold_kind` key), `Lagrange.Loop.Inbox`, `Lagrange.Loop.Watch`, `Lagrange.Loop.FileHold` and `Lagrange.Loop.Followup` (drop `hold_kind:` with `hold:`); `docs/agents/conventions.md`.
