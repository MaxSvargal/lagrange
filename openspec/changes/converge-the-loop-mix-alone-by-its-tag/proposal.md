## Why

A fix to the loop host's `lagrange-mix` shim, its seat runner, its settings (`/etc/lagrange/mix.env`), the accounts' `lane-run.env` or the health collector reaches 217 only through a full `mix host.converge`, which takes more than 10 minutes there even with `--check` (`## Evidence`). `--tags lane_gate` (`deployment/FR-477`, `packages/lagrange_host/test/host_converge_tags_test.exs:82`) shows the pattern for the lane gate entry, but the mix route (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/nobuild.yml:13`) has no tag of its own, so a one-line shim fix waits behind every other role's tasks, and a hotfix to the route is slow to land on the host whose loops it stalls.

## Evidence

- 2026-12-07..09, loop host 217.194.148.240: each fix to `lagrange-mix` or its settings went out by a full `mix host.converge`; the run took more than 10 minutes, and `--check` took as long, since every role's tasks are evaluated.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/nobuild.yml` on c0e1f7a194 installs `lagrange-mix`, `lagrange-mix-seat`, the mix settings, `lane-run.env` and the slot directory under no tag but the role's.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/health.yml` on c0e1f7a194 installs the health collectors and the health service and timer, also untagged.
- `packages/lagrange_host/test/host_converge_tags_test.exs` on c0e1f7a194: the `lane_gate` tag lists only the lane gate entry and the account include, and every other role's task listed is `always`.

## What Changes

- **`deployment/FR-2237`: the `loop_mix` tag.** The loop_host tasks that install the mix shim, the seat runner, the mix settings, the PATH entries, each account's `lane-run.env`, the fallback slot directory, and the health collectors, service and timer carry the tag `loop_mix`. `mix host.converge HOST --tags loop_mix` converges those tasks and the `always` tasks, nothing else.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2237` (added), beside `deployment/FR-477` (tag-scoped converge).

## Non-Goals

- Making the full converge faster.
- Tagging the other loop_host task files.
- Changing what the tagged tasks install.

## Metric

- Seconds to land a `lagrange-mix` fix on 217: over 600 in 2026-12-07..09; target under 90.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml`, `nobuild.yml`, `health.yml`: tags only.
- `packages/lagrange_host/test/host_converge_tags_test.exs`: one listing test.
- The orchestrator's hotfix route: a mix route fix converges with `--tags loop_mix`.
