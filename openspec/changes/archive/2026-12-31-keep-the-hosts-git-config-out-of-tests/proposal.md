## Why

Package tests read the git configuration of the machine they run on. On
2026-11-20 the first run on the check host (178.172.172.255, no
`~/.gitconfig`) failed tests that pass on the owner's Mac, whose global
config sets `init.defaultBranch` and an identity:

- `packages/gatehouse_openspec/test/gatehouse/open_spec/id_remote_test.exs`
  made its remote with `git init --bare` and no branch
  (`packages/gatehouse_openspec/test/gatehouse/open_spec/id_remote_test.exs:31`, now with `-b main`), then pushed `main`;
  the bare repository's `HEAD` named `master`. The orchestrator fixed it by
  hand.
- `Lagrange.Loop.ClaimsTest` (`git init --bare` with no branch)
  (`packages/lagrange_loop/test/lagrange/loop/claims_test.exs:13`) and
  `Mix.Tasks.Gatehouse.InstallTest` (`git init -q` with no branch) failed
  with "ambiguous argument 'HEAD'" and "the base main is no commit HEAD
  shares here".

MEASURED 2026-11-21 on `lane/p-gate-hermetic-ids`: 129 lines in
`packages/*/test` and `ops/test` run `git init` without `-b` or
`--initial-branch`. Each passes or fails by the host's `init.defaultBranch`,
and every new fixture copies the form it sees first.

## What Changes

- **A test-hygiene row refuses `git init` without a branch**
  (`testing/FR-1442`) in a test file: the argument list `["init", ...]`,
  `~w(init ...)` and the shell text `git init`, naming the line and
  `git init -b main` as the form to use. The 129 lines get `-b main`.
- **A test VM's git reads no host configuration** (`testing/FR-1443`).
  `Gatehouse.Tests.Recorder.attach/0`, which every package's test helper
  already calls (directly or through `LagrangeTestKit.start/1`), sets
  `GIT_CONFIG_NOSYSTEM=1` and points `GIT_CONFIG_GLOBAL` at a shipped file
  that holds only a fixed identity, so every `git` a test starts sees that
  identity and the repository's own config, nothing of the host's.

## Non-Goals

- `git init` in `lib` code: the three calls there do not read the branch
  name.
- Other host leaks (services, tools, environment variables):
  `run-every-gate-in-one-reference-environment` owns them.
- A ceiling row: the migration lands with the rule, so the count is 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1442` and `testing/FR-1443`.

## Impact

- `packages/lagrange_gen`: one row in `LagrangeGen.TestHygiene`.
- `packages/gatehouse`: `Gatehouse.Tests.Recorder.attach/0` sets the git
  environment; `priv/test_gitconfig` holds the identity.
- 129 fixture lines across `packages/*/test` and `ops/test`, and
  `packages/lagrange_loop/test/fixtures/loop/record.sh`.
- Products that run Lagrange's hygiene rows (Axonn, Reelsberry, RESHER) see
  the row on lines their diffs add.

## Metric

Test lines with `git init` and no branch: 129 on 2026-11-21, 0 after task 2.1.
