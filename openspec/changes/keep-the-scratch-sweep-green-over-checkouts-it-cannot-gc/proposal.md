## Why

`lagrange-scratch@dev1.service` ends `failed` (exit 1) every day since at least 2026-11-24, so the one automatic cleanup of the loop host looks broken and nobody reads its journal. Cause (design.md, `## Evidence`): the sweep runs `mix lagrange.loop gc` in every directory under `~/loops` that holds a `.git`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-scratch:59`, and `/home/dev1/loops/demo` holds only `.git` and `mix.lock`, so mix answers `The task "lagrange.loop" could not be found` and line 63 sets `status=1`. The parked runs the journal prints are not the cause: `gc` lists them and exits 0 (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1365`). Approved `deployment/FR-357` (`openspec/changes/archive/2026-12-29-keep-a-hosts-workspace-under-a-ceiling/specs/deployment/spec.md:3`) asks the sweep to run each account's `gc`, and says nothing of a checkout that cannot run it.

## What Changes

- **`deployment/FR-583`: the sweep skips a checkout that is no Mix project and exits 0 for what it keeps.** It runs `gc` only where `mix.exs` exists, writes one notice line per skipped checkout, and exits 1 only for a path it could not remove or a `gc` that failed in a Mix project. Worktrees and runs `gc` keeps (parked, interrupted, unclean) are printed and are not a failure.

## Non-Goals

- Any new thing the sweep removes (the gaps of the 2026-11-25 disk bridge are placed by SCRs and queued drafts, see the lane report).
- `Mix.raise` of `gc` when another owner's files stop a removal (`lagrange.loop.ex:1377`): that stays a failure of the sweep (`deployment/FR-357` names it).

## Capabilities

### Modified Capabilities

- `deployment`: `deployment/FR-583` (added).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-scratch`, `packages/lagrange_host/test/loop_host_scratch_skip_test.exs`.
- Matches checked 2026-11-25 (`git grep` of `openspec/changes` on origin/main): `keep-a-hosts-workspace-under-a-ceiling` (approved, FR-357, no skip rule), `skip-the-docker-prune-while-a-molecule-run-holds-the-docker` and `drop-the-build-caches-of-idle-loop-slots-and-end-orphan-test-helpers` (drafts of lane/diskrole-1125, other behaviour in the same script). None covers it.
- Converge: role `loop_host`, tag `loop_host` (the script is copied by `scratch.yml`).
