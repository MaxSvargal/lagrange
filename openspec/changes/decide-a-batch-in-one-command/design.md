## Decisions

- **Replay, not a rule about directories.** `Gatehouse.OpenSpec.ApproveReplay` already writes the approval again and compares. For the staged case the parent is HEAD and the result is the index. Several changes need nothing more, and one foreign byte in any of them refuses the commit.
- **The staged pass needs the actor of a person's approval.** An `agent` or a `runner` with the same index stays refused, as their commit is.
- **The whole approval is one commit.** A gate that is red for the want of all of them turns green with that commit. The proposals go into a commit before it, so the approval still moves a file that is in HEAD.
- **`--check` runs the gate on a clone.** It approves there with hooks on and prints the commit's refusal. The clone reuses the build, as the lane copy does.
- **Two more runbook kinds, no shell kind.** `approve ARG...` runs `mix gatehouse.openspec.approve`, `instruct ARG...` runs `mix gatehouse.instruct`. Each keeps its own refusals. `check` already runs any other command.
- **A step is done when the tree says so**: an approval whose contract equals the proposal's, a merge whose branch is an ancestor, a commit with nothing to commit. No state file.

## Forward review

### Related changes

- `pass-an-approval-through-the-readonly-step` (`verification/FR-9156`): this change replays the index the way it replays a commit.
- `check-a-change-ready-before-it-is-approved` (`verification/FR-9127`) judges the text of a change; `verification/FR-9172` judges the commit. Neither replaces the other.
- `queue-each-person-step-for-the-person-or-a-granted-session` queues runbooks; it gains the two kinds with no work of its own.

### Options

Two-way door: each part can be removed alone. The other option was a list of allowed directories in each product; it repeats the approval rules and drifts from them.

### Load and time budget

One gate run for a batch in place of one per change. The dry run adds one clone and one gate run, asked for by name.

### Complexity

One function in `ApproveReplay`, one comparison in `ProposedContract`, two kinds and one option in `Runbook`. No new module.

### Resource bounds

The replay copies one tree and the clone is removed at the end. The number of changes has no cap: the caller names them.

### Recursion and re-entry

A second run of a runbook skips what is done; two runs at once meet the lock of `git commit`.

### Failure and degraded mode

A replay that cannot run passes nothing. A dry run that cannot clone fails and names why; the working tree is never touched.

### Security and tenancy

The staged pass opens a read-only path only for content the approval itself writes, and only for an actor who may approve. No tenant data is involved.

### Public interface

`mix gatehouse.openspec.approve CHANGE... --check`, `mix gatehouse.person RUNBOOK --dry-run`, the kinds `approve` and `instruct`, and `Gatehouse.OpenSpec.ApproveReplay.staged/2`.

### Observability

One line per step with its exit, `skipped` for a step already done; the commit gate's refusal is printed whole.

### Second and third step

RESHER's readonly step calls the public function after its next pin raise.
