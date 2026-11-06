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

## Risks / Trade-offs

- **A planner names an app in a task just to pass D2.** The reviewer of
  the plan (`coding-loop/FR-027`) reads the tasks; a task that names an
  app it never creates fails its own verify step.
- **Removing a requirement changes the obligations lock.** The archive
  commit rewrites the lock as `docs/agents/gates.md` asks, in the same
  commit.

## Open Questions

None; D1 to D6 record the planner's decisions.
