## Context

`gatehouse` already reads a diff against a base ref (`Gatehouse.ChangedFiles`,
`TestHygiene`'s added lines), runs steps by name with findings as JSON
(`mix gatehouse.step --format json`) and keeps a catch ledger every
worktree shares (`Gatehouse.Catches`). `gatehouse_openspec` already reads a
change's tree and its tasks (`Status`, `PendingGraders`). The checks
here are diff comparisons over those readers; none needs a new reader.

The rules come from `pawl`, where they ran in bash against `git diff`:
`agent_gamed_tests` (`lib/integrity.sh:81-279`), `agent_touched_frozen`
(`lib/scope.sh:59-65`), the task marker baseline
(`lib/integrity.sh:297-313`, `lib/converge.sh:149-156`) and `pawl_baseline`
(`lib/worktree.sh:103-133`).

## Decisions

- **Refuse an agent, report a person.** Each check asks who is committing.
  `GATEHOUSE_ACTOR=agent` comes from the plugin's `precommit.sh` and from a
  loop's runner; anything else is a person. A person edits contracts, task
  lists and read-only paths by design, so blocking them would push the
  check off. Alternative: block everyone and add a bypass flag. A flag an
  agent can type is no control, so it is rejected.
- **Count assertion lines, not assertions.** A line matching the pattern
  counts once. This is what `pawl` counted and it misses an assertion folded
  into a helper. Parsing the AST would catch more and tie the rule to one
  test framework, so it is left for a later change.
- **A rewritten test needs a source change beside it.** A diff that changes
  an existing test file and no file under `lib/` is refused. A diff that adds a
  new test file is never refused by this clause.
- **The task ledger reads the base ref, not a snapshot.** The base is the
  same ref every other diff rule reads, so a loop and a session agree.
- **One base ref, set once.** `mix gatehouse.run --base REF`, then
  `base:` in `.gatehouse.exs`, then `main`. `.gatehouse.exs` is evaluated
  (`gatehouse/lib/gatehouse/config.ex:65`), so a product that names its
  base in its own variable reads it there with `System.get_env/2`; a
  `GATEHOUSE_BASE_REF` layer would be a second way to say the same thing.
  The flag is for a caller that knows its base, such as a loop's run.
  Alternative: a flag per task. Three checks reading three flags would
  disagree on the base, which is the failure the `pawl` baseline guarded
  against, so it is rejected.
- **`--json` lives here.** The loop's run reads each step's result from
  `mix gatehouse.run GATE --base BASE --json`
  (`run-a-change-through-a-coding-loop`, `coding-loop/FR-003`); the gate
  runner is this draft's, so the flag is too. Each line comes from
  `Gates.run/2`'s `on_result:`.
- **The base branch itself is skipped.** When the current branch is the
  base, a diff against the base is only what is staged, and the person or
  loop on it is the one merging; the read-only, task-ledger and
  test-integrity steps end `skipped` with that reason. A detached HEAD
  equal to the base is the same case.
- **`tick_requires:` is one list.** Assumption: a product requires the same
  evidence for every ticked task with behaviour; a per-level list waits for
  a product that needs it.
## Reuse record

- `Gatehouse.ChangedFiles` and the added-lines reader in
  `Gatehouse.SourceRules.TestHygiene`.
- `Gates.run/2`'s `on_result:` for `--json`.
- `Gatehouse.OpenSpec.Tree` and the task parser in `Gatehouse.OpenSpec.Status`.

## Risks / Trade-offs

- **A refactor that moves assertions into helpers** is refused for an agent.
  The finding names the counts; a person commits it, or the agent adds the
  helper's assertions back in place.

## Enforcement

`TestIntegrity` is a `Gatehouse.SourceRules` module, the `:readonly` step
and `TaskLedger` are gate steps that `precommit` runs, and the actor comes
from the environment the plugin's `precommit.sh` and a loop's runner set,
so an agent cannot reach a commit without them. The base resolver is one
function every one of the three checks calls. A test per scenario drives
the step over a temporary repository with a base branch.

## Implementation notes

- **The soft dependency.** `stop-the-gates-reporting-green` is partly
  done on `main`. This change needs only its task 1.1, the four step
  outcomes with `{:skipped, reason}` and `{:warned, detail}`, and that task
  is done. Its open tasks are not read here: the canary's full run, remote
  enforcement, the async rule and the compile race. No gap is left.
- **The diff starts where HEAD left the base.** `Gatehouse.Base.changes/2`
  diffs the working tree, plus untracked files, against
  `git merge-base REF HEAD`. The task ledger reads `tasks.md` at that same
  commit. A two-dot diff against the ref itself was tried first. It counted
  the base's own later commits as the work's, inverted: on this lane, once
  `main` moved five commits ahead, five test files `main` had added
  assertions to were reported as losing them. Task 1.1's oracle ("against
  `main` S3 finds nothing") holds only under that two-dot reading. Under
  the merge base, S3's work differs from both refs, and the step names the
  base it read. The test that guards this instead: commits the base gains
  after the work left it are not listed.
- **`--base` is carried in the application env.** `Gatehouse.Base.with_ref/2`
  sets `:gatehouse, :base` for one gate run and restores it afterwards.
  Steps run in their own processes, so the flag cannot travel through a
  step's arguments. `Gatehouse.Base.ref/1` reads the env first.
- **A detached HEAD at the base is the base; a named branch is not.**
  `Gatehouse.Base.skip/2` skips on the base branch and on a detached HEAD
  at the base commit, as the decision above says. A named branch cut from
  the base and not yet committed to is checked; otherwise every new
  branch's first commit would pass unread. The spec text is wider:
  `scr/001-a-fresh-branch-at-the-base-skips-its-first-commit.md`.
- **An unknown base fails the step.** A base that names no commit is
  refused with a message that says how to name one. A project whose trunk
  is not `main` therefore learns about `base:` on its first run.
- **One actor reader.** `Gatehouse.Actor.current/0` parses
  `GATEHOUSE_ACTOR`. `Gatehouse.Actor.outcome/3` turns findings into
  `{:error, _}` for an agent, or `{:warned, _}` with a report for anyone
  else. Each check takes `actor:` and `base:` options, so its tests set
  neither the environment nor the application env.
- **`TestIntegrity` runs two ways.** As a `Gatehouse.SourceRules` module
  it reports into the `source_rules` step, which this repository's
  `.gatehouse.exs` lists. On the base it finds nothing, because a rule
  cannot end its step `skipped`. The built-in `:test_integrity` step runs
  it alone and ends `skipped` on the base, as S5 says. A project lists one
  form or the other, not both.
- **Test files are the `source_rules: [tests:]` globs**, the ones
  `TestHygiene` scans, else `**/test/**/*_test.exs`. A file under `lib/`
  is any path with a `lib` directory, so `packages/p/lib/x.ex` counts.
  The assertion pattern is `source_rules: [integrity: [assertions:]]`.
- **`readonly:` is read from both trees.** The globs are the union of the
  working tree's `.gatehouse.exs` and the one at the merge base. The first
  S1 test edited `.gatehouse.exs` to `readonly: []` and passed unread,
  because the step read only the edited file. That is the edit the setting
  exists to stop.
- **This repository runs the read-only step and sets no `readonly:`.** The
  step is in `Ops.Gates`' precommit and finds nothing until the owner names
  the paths. Parallel lanes edit `.gatehouse.exs` today. Once the plugin
  exports `GATEHOUSE_ACTOR=agent`, a `readonly:` here would block those
  lanes, so the choice is the owner's. `mix gatehouse.install` sets it for
  a new project.
- **Where S3 and S5 are tagged.** Task 1.1 adds the resolver before any
  step reads it. S3 is tagged on the read-only step's test (task 2.2). S5
  is tagged once all three steps exist (task 2.3).
- **The task ledger is a gate step, not a `Gatehouse.Check`.** A check
  returns findings and cannot end its step `skipped`, which S5 asks for on
  the base. `Gatehouse.OpenSpec.TaskLedger.step/0` is the step a project
  lists; this repository's `Ops.Gates` runs it in `precommit` after the
  read-only step. It is not in `Gatehouse.OpenSpec.checks/0`, whose checks
  read the tree and know no base.
- **The ledger keys a task by its number.** A task is a `- [ ]` or `- [x]`
  line, keyed by the number it starts with, else by its whole line. Its
  text is that one line; the indented notes under it may grow, since that
  is where a tick's evidence goes. A task without a number whose line
  changes reads as lost. `Gatehouse.OpenSpec.Status`'s parser joins the
  notes into the text, so the ledger keeps its own reader of the same
  lines.
- **A tick is judged once.** Only a task ticked in the working tree and not
  at the base needs the `tick_requires:` lines. A new change's ticked task
  needs them too, since the base holds no tick.
- **An archived change is read at its new path.** A `tasks.md` the diff
  deletes is compared with a `changes/archive/<date>-<name>/tasks.md` it
  adds, so archiving loses no task. Deleting a change outright loses every
  task.
- **This repository sets no `tick_requires:`.** Lagrange asks for
  `Fault-injection:` and `Caught-by:` on tasks with behaviour only, and the
  ledger cannot tell which those are; one list for every tick would block
  a docs task. The step still keeps tasks and their text. The choice is the
  owner's, as for `readonly:`.
- **A `--json` finding is read from the step's message.** A step returns
  text, not findings, so the task reads three line shapes: `file:line:`
  as compilers and Credo print, a path the formatter lists (`* path`, or
  an absolute path with colour, as Elixir 1.20 prints it), and
  `file.ext: message` as the diff checks print. A message with none of
  them is one finding with no file, so no text is lost. Steps returning
  `Gatehouse.Finding`s would make this exact; that is a change to every
  step's run function and is left for later.
- **Both diff rules stay `Gatehouse` code, not Credo.** `TestIntegrity` is
  a `Gatehouse.SourceRules` module and `Readonly` a gate step. Both need
  the base ref and `GATEHOUSE_ACTOR`, which a Credo check, reading one file
  at a time, has neither of.

## Deferred

By the owner's simplification review (2026-11-05):

- **A failure already on the base does not block** (the first text of
  `verification/FR-1005`, whose id now holds `--base` and `--json`: the
  failing steps rerun on the base in a scratch worktree, findings cached
  per commit, `at base` findings pass).
  A loop's start already refuses a red base before any coder turn
  (`coding-loop/FR-021` in `run-a-change-through-a-coding-loop`), so a
  coder never starts on one. Build it when a product's base is green at
  the start and still shows failures an agent did not cause; it would
  take `spend-fewer-heavy-runs`' `fails alone` verdict
  (`testing/FR-1006`) and `make-the-gates-agree`'s per-commit key
  (`testing/FR-940`).
- **The `GATEHOUSE_BASE_REF` override.** `.gatehouse.exs` is evaluated, so
  `base:` reads any variable a product names; `--base` covers a caller.

## Open Questions

None.
