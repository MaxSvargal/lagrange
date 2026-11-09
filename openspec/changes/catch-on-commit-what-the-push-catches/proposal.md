## Why

Several checks that keep `main` green run only at push, or only in a
suite nobody runs before a commit, so a lane's commit is green and
`main` goes red later (debt register 71, 101, 103):

- **The proposed contract check runs only at push.**
  `Gatehouse.OpenSpec.ProposedContract` (`verification/FR-1033`) is part
  of `mix openspec.check`, which runs once per push. A planner that
  writes a wrong `proposed/contract.yaml` learns it a push later. It
  also accepts a `test:` path for an app that neither exists nor is
  created by the change: `split-the-core-from-the-agent-studio` names
  test paths in apps that no task of it names.
- **Contract readers read lines.**
  `Gatehouse.OpenSpec.ArchivedScenarios` finds an archived contract's
  `test:` entries with a line regex, and the coding loop's drafts read
  the contract's test files for a task's write set. A contract written
  in YAML's flow style, or with a quoted key, reads as empty.
- **The package-test word and key checks run only in the ops suite.**
  The `package_tests` step of `precommit` runs
  `Gatehouse.Tests.SuiteChecks` only; `Ops.PackageTests` adds
  `:app_refs` and `:vocabulary`, which only
  `ops/test/promoted/make_the_framework_tests_open_source_ready/package_tests_test.exs`
  runs over today's tree. A builder word in a package test passes the
  commit and turns the ops suite red.
- **A living requirement names what Lagrange no longer holds.**
  `verification/FR-061` grades smoke files under `apps/axonn_web`, a
  product that left this repository, and its scenario names
  `PhoenixTest.Playwright`, which `Gatehouse.OpenSpec.SpecRefs` reports
  on `main` (`openspec/specs/verification/spec.md:1028`).
- **An approval refusal reads wrong.** The approve command's
  orchestrator mode joins its reasons after "it", and the contract
  reasons start with "its", so the person reads "it its proposed
  contract names the app ...".
- **Three reds of 2026-11-09 reached the server only.** A test file's
  compile warning failed prepush's `--warnings-as-errors`, which no
  precommit step compiles; a fixture passed under macOS's bash `sh`
  and failed under the server's dash; and `image_packages` read the
  diff against `HEAD`, so on a committed change it said "unaffected"
  while prepush failed it.

## What Changes

- The `Gatehouse.OpenSpec` extension adds a diff-scoped
  `proposed_contract` step to `precommit`, and the check refuses a
  `test:` entry for an app that is neither a project app nor named by a
  task of the change (`verification/FR-1046`).
- Every reader of a contract file parses it with
  `Gatehouse.OpenSpec.Contract.parse/1` (`verification/FR-1047`).
- The `package_tests` step runs every check `Ops.PackageTests.checks/0`
  names (`verification/FR-1048`).
- `verification/FR-061` leaves Lagrange's living spec; it is Axonn's.
- Each refusal reason reads as a clause after "it"
  (`verification/FR-1049`).
- `precommit` scopes its steps by the diff from the fork with the base
  (`verification/FR-1172`), and `image_packages` lists every input.
- `boundary.packages` runs on a package's `test/` too and loads the
  changed packages' test files with warnings as errors
  (`verification/FR-1173`).
- The gates' test lanes find `sh` as dash where dash exists
  (`verification/FR-1174`).

## Non-Goals

- Moving the whole of `mix openspec.check` to the commit. Only the
  proposed contract check moves, scoped to the changes the diff touches.
- Writing Axonn's spec. Its owner restates `verification/FR-061` there
  if Axonn still wants it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1046` to `verification/FR-1049`
  and `verification/FR-1172` to `verification/FR-1174`, and removes
  `verification/FR-061`.

## Impact

- `gatehouse_openspec`: the `proposed_contract` step,
  `Gatehouse.OpenSpec.ProposedContract`'s app rule,
  `Gatehouse.OpenSpec.ArchivedScenarios` reading through
  `Gatehouse.OpenSpec.Contract`, and `Gatehouse.OpenSpec.Escalation`'s
  reason text.
- `lagrange_ops`: the `package_tests` step in `Ops.Gates.Runs` runs
  `Ops.PackageTests.findings/3` for each of its checks;
  `Ops.Gates.Runs.boundary_packages/2` loads test files,
  `Ops.DiffScope` scopes it on `test/`, `Ops.Lanes` puts dash first,
  and the `image_packages` step lists its inputs.
- `gatehouse`: `Gatehouse.Gates.changed/0` reads the fork diff.
- `openspec/specs/verification/spec.md` at archive: `verification/FR-061`
  removed, `openspec/specs/obligations.lock` rewritten in the archive
  commit.

## Consumers

- Every product that installs `gatehouse_openspec`: a wrong proposed
  contract fails the planner's commit, not a later push.
