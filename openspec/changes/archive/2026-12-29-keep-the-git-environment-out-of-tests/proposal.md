## Why

On 2026-12-10 at 17:14Z every commit of the loop on the check host 178 failed:
the loop checkout `/home/gate/loops/lagrange` had `core.bare = true` in its
`.git/config`, so git refused every command that needs a work tree. Nothing in
the loop writes `core.bare`.

Evidence:

- A path-less `git init --bare` run with `GIT_DIR` set initializes the
  repository `GIT_DIR` names, not the current directory, and writes
  `core.bare = true` into that repository's config. Reproduced in a temporary
  directory: `git init -q -b main checkout`, then
  `GIT_DIR=checkout/.git git init -q --bare -b main` from another directory
  leaves `core.bare = true` in `checkout/.git/config`. The scenarios
  `testing/FR-9160/S1` and `deployment/FR-2625/S1` replay that flip as their
  oracle.
- `packages/gatehouse/test/gatehouse/base_ref_test.exs:153` ran
  `git!(origin, ["init", "-q", "--bare", "-b", "main"])` with no path, relying
  on the current directory. A test VM started by a loop git hook or a
  `git -C` wrapper inherits `GIT_DIR` from its caller, and the init then lands
  on the caller's repository: the loop checkout.
- `LagrangeTestKit.start` already drops seven git location variables
  (`testing/FR-1620`), but a package test VM that does not start the kit
  (Gatehouse's own suites) kept them.

## What Changes

- Every package test VM deletes the git location variables (`GIT_DIR`,
  `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY`,
  `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_PREFIX`) through one shared helper,
  `Gatehouse.Tests.GitEnv.isolate/0`, which `Gatehouse.Tests.Recorder.attach/0`
  calls (`testing/FR-9160`). The hermetic git config of `testing/FR-1443`
  moves into the same helper.
- A test-hygiene row refuses a `git init --bare` with no path in a test file
  (`testing/FR-9161`); `base_ref_test.exs:153` names its path.
- The loop host role sets a loop checkout marked bare back to a work tree on
  each converge, and the health collector does so on each run, as the account,
  and the health pass raises a `bare:PATH` alert for each one it found
  (`deployment/FR-2625`).

## Capabilities

### New Capabilities
- none

### Modified Capabilities
- `testing`: two ADDED requirements (`testing/FR-9160`, `testing/FR-9161`).
- `loop-host`: one ADDED requirement (`deployment/FR-2625`).

## Impact

Apps: gatehouse, lagrange_gen, lagrange_host, lagrange_loop.

- `packages/gatehouse/lib/gatehouse/tests/git_env.ex` (new),
  `packages/gatehouse/lib/gatehouse/tests/recorder.ex`.
- `packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex`, `ops/seams.exs`,
  `docs/agents/testing-practices.md`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units`.
- `Lagrange.Loop.HealthPass.BareCheckout` (new) and `Lagrange.Loop.HealthPass`.
