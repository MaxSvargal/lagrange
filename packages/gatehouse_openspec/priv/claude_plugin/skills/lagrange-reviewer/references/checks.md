# Checks a command decides

Run each git command with one `-C` holding an absolute path. Run other
tools from the worktree in a subshell, `(cd /abs/lane && mix ...)`, and
never put a git command inside that subshell.

## Committed

```sh
git -C LANE status --porcelain
```

Empty output passes. Anything else: send back, naming the paths.

A lane makes one commit at its end (`task_commit CHANGE --ticked`), with
a checkpoint commit only before a risky step or a handover. Read each
task's history from its tick and evidence lines in `tasks.md`, never from
the number of commits or `Task:` trailers: one commit for many tasks is
not a finding. Its precommit verdict was recorded by the commit itself,
on the staged tree.

## Trial merge and gates

`mix gatehouse.handback --cheap`, run in the lane, merges the current base in a
throwaway worktree and runs the product's static checks there:

```sh
(cd LANE && mix gatehouse.handback --cheap)
```

Its verdict is the row `handback-cheap` of the merged tree. Without `--cheap`
it runs the whole prepush, which only the train, the loop and the orchestrator
start. The precommit gate on the merge is run by hand:

```sh
git -C LANE worktree add --detach SCRATCH HEAD
git -C SCRATCH merge --no-commit BASE_BRANCH
(cd SCRATCH && mix precommit)
git -C LANE worktree remove --force SCRATCH
```

Copy the lane's `_build` and `deps` into SCRATCH first (`cp -Rc` on
macOS) so the checks do not rebuild from nothing. A reviewer runs no prepush or full suite
(`gates/FR-1580`, refused with exit 77): the train or the loop runs the one
prepush.

## A lane's finding or the base's

Run the failing step on the base alone. A finding that fails there too
is the base's: note it in your reply to the orchestrator, which turns
it into a draft change; do not send it to the lane.

## Protected paths

```sh
git -C LANE diff --name-only BASE_BRANCH...HEAD
```

Refuse any path under the living specs tree, an approved change's
`contract.yaml`, the
principles file, the git hooks directory, `.gatehouse.exs`, and any
approved change's `proposal.md` or `specs/`. Read the change's
`.openspec.yaml` `status:` to tell approved from draft. An SCR file
under an approved change's `scr/` is allowed: it proposes, it does not
edit.

## Task records

For each `- [x]` line the diff adds to a `tasks.md`: the task text says
how it was verified, and a task whose verify step names a behaviour
scenario has `Fault-injection:` and `Caught-by:` lines under it.

## Named apps

For each `app:` value in the change's `proposed/contract.yaml` (or
`contract.yaml`), search `proposal.md` for it as a whole word. For each
resource module, search for its full name or its last segment in
backticks. Each miss is one finding: "add `APP` to the proposal's
Impact".

## Ids

```sh
(cd SCRATCH_OR_LANE && mix gatehouse.openspec.ids)
```

A collision between a draft and another change: the lane renumbers its
draft (`mix gatehouse.openspec.id_next` gives the next free id). An
approved id is never renumbered.
