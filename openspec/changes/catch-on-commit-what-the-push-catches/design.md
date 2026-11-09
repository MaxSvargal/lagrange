## Context

`mix openspec.check` runs once per push (`docs/agents/gates.md`). That
was chosen so the commit path stays cheap, and it is right for checks
over the whole tree. The proposed contract check is different: it reads
only the changes a planner touches, so it is cheap on the diff, and its
findings are a planner's to fix in the same session. The package-test
step is already on the commit path; it just skips two of the checks its
suite asserts.

## Decisions

- **D1. Scope the proposed contract step to the diff.** The step reads
  a change only when the diff changes its proposed contract, `specs/` or
  `tasks.md`, since any of the three can break the cross-check. The
  whole-tree run stays in `mix openspec.check` at push, so a change that
  went bad through another change's edit is still caught there.
  `docs/agents/gates.md` says no step runs twice on one path; commit and
  push are two paths, so the wiring test stays green. Alternative: move
  `mix openspec.check` to the commit (rejected: it is a whole-tree run
  and the reason push exists).
- **D2. An app is real when the project has it or the change creates
  it.** A draft may map scenarios to a package it creates, so "the app
  exists" would refuse every new package. A task line naming the app in
  backticks is the planner's statement that the change makes it. A path
  must start with `test/` and end in `_test.exs` because the scenario
  links check reads tests only there. Alternative: accept any app
  (rejected: `split-the-core-from-the-agent-studio` shows guessed apps
  pass unnoticed until a loop tries to write the test).
- **D3. One parser.** `Gatehouse.OpenSpec.Contract.parse/1` is the reader
  `verification/FR-1033` already names; every reader goes through it.
  The plan's task greps the readers so none is missed.
- **D4. Run the suite's checks in the step, not the suite in the
  commit.** The ops test asserts today's tree is clean; the step checks
  the diff with the same functions, so the commit fails where the suite
  would. Alternative: run the ops suite in `precommit` (rejected: a
  suite per commit is the cost the gates moved off the commit path).
- **D5. Remove `verification/FR-061` instead of baselining its ref.**
  A `refs:` baseline row would silence the finding and keep a
  requirement nothing here can meet. Removal at archive is the honest
  fix; Axonn's owner decides whether Axonn restates it.
- **D6. Reasons are clauses, the joiner stays.** The approve command
  keeps "the person's to decide: it " and "; it " as the joiner, so the
  fix is in the reason text alone, and every reason is checked by one
  scenario per kind in the existing tests plus `verification/FR-1049/S1`.

- **D7. Scope by the fork, not by `HEAD`.** The red: `image_packages`
  failed the server prepush after 3a6c86c35 and 4b3eeca24, while the
  background precommit of 3a6c86c35 at 19:32Z called it unaffected.
  The gate worker runs on a clean shadow worktree, and `Gates.changed/0`
  read only the diff against `HEAD`, so every scoped step of a committed
  change was unaffected. It now reads `Gatehouse.Base.changes/2`, the
  fork diff `verification/FR-1003` already defines. The step's inputs
  also gain `roles.exs`, `LagrangeHost.Playbook` and the task, which
  decide which roles the image reads. Alternative: widen the paths
  alone (rejected: the step was unaffected by its own listed path).
- **D8. Load test files inside `boundary.packages`.** The red: the
  server prepush of 8e17ed69 failed `mix test --warnings-as-errors` on
  `~S|...\|...|`, deprecated in Elixir 1.20, in a test no precommit
  step compiles. The owner froze new steps on 2026-11-09, so the load
  extends the step that already compiles each changed package in
  `MIX_ENV=test` with its own build. `--dry-run` compiles the test
  files and runs none. Measured with a warm build:
  `packages/lagrange_host` 3.5 to 4.2 s, `packages/lagrange_kernel`
  19.5 s, side by side over packages. Whole, as `prepush` runs it, the
  step loads nothing, since the suites compile the same files.
- **D9. Dash first on the lanes' `PATH`.** The red: the same prepush
  failed `deployment/FR-267/S3` under dash, which `/bin/sh` is on the
  server, from 24299a2c9 until 8e17ed697; bash, macOS's `/bin/sh`,
  passed it. The test's fake `ssh` runs `sh -c` from the `PATH`, as do
  most fixtures here. A `sh` link to dash in `_build/dash-sh` replays
  it: `host_deploy_test.exs` with 8e17ed697 reversed passes 8 of 8
  under bash and 7 of 8 with the link. `dash -n` was rejected: it only
  parses, `deploy.sh` is bash, and the failing script is written at
  run time. A fixture that names `/bin/sh` still meets bash on macOS.
- **D10. No `depends_on`.** What tasks 1, 2 and 4 read from
  keep-people-on-the-specs-and-agents-on-the-code, the modules
  `Gatehouse.OpenSpec.ProposedContract`, `Contract` and `Escalation`
  and the approve command, is on `main`. Its open tasks 2.1, 3.2 and
  4.1 change nothing this change reads.

## Risks / Trade-offs

- **A test helper that needs a service.** `--dry-run` still runs
  `test_helper.exs`, so the kernel's load needs its database, as its
  suite does. A load that fails without a warning names the package
  and the output's tail.
- **A branch far from its base scopes more.** A lane with many commits
  runs more scoped steps on each precommit; that is the work the push
  runs anyway.

- **A planner names an app in a task just to pass D2.** The reviewer of
  the plan (`coding-loop/FR-027`) reads the tasks; a task that names an
  app it never creates fails its own verify step.
- **Removing a requirement changes the obligations lock.** The archive
  commit rewrites the lock as `docs/agents/gates.md` asks, in the same
  commit.

## Open Questions

None; D1 to D10 record the decisions.
