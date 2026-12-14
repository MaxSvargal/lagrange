## Why

`mix openspec.check` on `main` turns red without any commit: a debt row whose expiry date passes, or a citation whose target an unrelated change moved or archived (`## Evidence`). Nothing runs the check on `main` between pushes, so the first lane that pushes after the date finds it in its own pre-push gate, as a failure it did not cause, and either fixes it inside an unrelated change or waits. The health pass already turns a red full prove of `main` into one alert item (`coding-loop/FR-1968`, `packages/lagrange_loop/lib/lagrange/loop/health_pass/main_red.ex:19`), and the nightly dependency unit (`catch-dependency-drift-on-main-each-night`, `coding-loop/FR-804`, `deployment/FR-431`) already runs once a night at the mirror's `main` tip; neither runs `openspec.check`.

## Evidence

- 2026-12-07..09, Lagrange `main`: `mix openspec.check` reported the expired debt row `verification/FR-1069/S3` and a dead citation in `keep-a-sandboxs-workspace-on-its-gateway`; both appeared without a commit touching them, and every lane's push gate reported them as pre-existing failures.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass/main_red.ex` on c0e1f7a194: reads the land queue's prove record only.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-deps-drift` on c0e1f7a194: the nightly unit starts `mix lagrange.loop deps_drift` and nothing else.

## What Changes

- **`coding-loop/FR-2172`: the nightly unit runs `openspec.check` on `main`.** `mix lagrange.loop openspec_check` runs `mix openspec.check --all` in the seat's clone at the mirror's `main` tip after the dependency bump. When it fails, it opens one inbox item keyed `openspec-check:REPO` naming each failing step, and, for an expired debt row or a dead citation, opens a draft change `repair-mains-openspec-check` on a lane pushed to the server, or extends that draft's `## Evidence` with the new findings when it is open. A green night resolves the item.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2172` (added), beside `coding-loop/FR-804` (the nightly bump) and `coding-loop/FR-1968` (the main record finding).

## Non-Goals

- Repairing the findings automatically: the draft goes through approval and a lane as any other.
- Running `openspec.check` more often than nightly.
- Drafts for failing steps other than expired debt rows and dead citations: those get the inbox item only.

## Metric

- Days `main`'s `openspec.check` is red before a draft exists: 2 or more in 2026-12-07..09; target at most 1.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.OpenspecCheck` and the `openspec_check` subcommand of `mix lagrange.loop`, reusing `Lagrange.Loop.Inbox` and the lane and push steps of `Lagrange.Loop.DepsDrift`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-deps-drift`: also runs `openspec_check`.
- `packages/lagrange_loop/test/lagrange/loop/openspec_check_test.exs`: new.
