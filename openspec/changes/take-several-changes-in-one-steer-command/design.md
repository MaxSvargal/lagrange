## Context

`hold`, `unhold` and `priority` write a change's `.openspec.yaml` in one commit each (`coding-loop/FR-429`, `coding-loop/FR-055`); `claim` and `release` push or delete one `refs/claims/<change>` ref each on the claims remote (`coding-loop/FR-241`, `coding-loop/FR-391`). The orchestrator reaches them through `mix lagrange.loop` on the loop host or through the MCP tools, whose `args` array is passed to the command line as it is (`Lagrange.Loop.Mcp`).

## Goals / Non-Goals

Goals: one call for many changes, one boot, one commit for the file-writing commands, all-or-nothing checks. Non-goals: an atomic multi-ref push for claims; batch forms of other commands.

## Decisions

- **D1. One batch path; one change is a list of one.** `FileHold.hold/4` and `unhold/3` take a name or a list. `Priority.set/4` and `prepare/4` call `set_all/3` and `prepare_all/3` with one pair; `Steer.priority/4` calls `Steer.priorities/3`. `Claims.claim/4` and `release/5` call `claim_all/4` and `release_all/5` with one change and unwrap the one result. No second code path exists for the single form.
- **D2. Check everything, then write once.** Every change is read from the base (and, for `unhold`, its `hold_by` checked) before any file is touched; every refusal is collected and named in one error, so the orchestrator fixes the call in one go. A name given twice is refused, not silently merged. A refused call leaves the base and the working tree untouched; a refused commit restores every file it wrote, as the single form restores one.
- **D3. One commit, one trailer per change.** The subject is the single form's for one change (`Hold A`, `Set the priority of A to 2`) and `Hold N changes`, `Lift the hold on N changes`, `Set the priority of N changes` for several; the body carries one `Change:` line per change, which `Gatehouse.OpenSpec.Rate` already reads as several. A `priority` batch lists only the changes whose file changes; one that already carries its value needs no line, and a batch where none changes is `already applied` with no commit (`coding-loop/FR-801`). The whole batch is one steer of the `priority` subject, so one `--rev` covers it.
- **D4. Claims: one read checks the batch, then one ref per change.** `claim_all/4` reads the live claims once; with more than one change it refuses the batch, pushing nothing, when any change is held by another or conflicts by its locks; the batch's own changes are passed as `except:` so they do not conflict with one another. With one change the take itself answers `taken`, under its own lapse rule, as today, so the single form is unchanged. After the check each ref is pushed as before; a race that the remote refuses after the check leaves the others taken and names the refused one (exit 1). An atomic push would need a new remote protocol for little gain: the check already covers the case the orchestrator meets.
- **D5. `priority` arguments.** Exactly two arguments without `=` are `CHANGE N` as today; otherwise every argument must be `CHANGE=N|none`. Every value is parsed before anything runs, and every bad one is named.
- **D6. MCP tools unchanged in shape.** The tools take `args` as an array of strings already, so `["A", "B", "--reason", "R"]` works once the command does; only the usage lines that feed the descriptions change.

## Risks / Trade-offs

- [A large batch makes one commit that a reviewer reads as one act] -> each change has its own `Change:` trailer and its own output line, so the act is still per change in the log.
- [A claim race after the check leaves part of a batch taken] -> the call exits 1 naming the refused change; the taken claims are the caller's and drop with one `release`.

## Evidence

- Owner report, 2026-12-10: 12 orchestrator holds took over 10 minutes on the loop host, and parallel calls failed on `index.lock`.
- Code at base `39113bdf38`: `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:320` to `:327` and `:433` to `:437` match one change per command; `packages/lagrange_loop/lib/lagrange/loop/file_hold.ex:77` and `packages/lagrange_loop/lib/lagrange/loop/priority.ex:55` write one file per commit; `packages/lagrange_loop/lib/lagrange/loop/mcp.ex:99` passes the tool's `args` array to the command line unchanged.
- Tests, 2026-12-10, `cd packages/lagrange_loop && mix test test/lagrange/loop/batch_steer_test.exs`: 5 tests green, each fault injection of tasks.md turns its scenario red; the 46 test files that use `FileHold`, `Priority`, `Steer`, `Claims`, `Commands` or `Mcp`: 301 passed.

## Forward review

### Related changes

- `hold-a-change-from-its-spec-file` (`coding-loop/FR-429`): extended; its `hold` and `unhold` take several changes.
- `start-a-loop-when-a-change-is-approved` (`coding-loop/FR-055`): extended; `priority` takes pairs.
- `fix-five-loop-gaps-found-on-1120` (`coding-loop/FR-241`) and `claim-a-change-for-a-named-branch` (`coding-loop/FR-391`): extended; `claim` and `release` take several changes.

### Options

Two-way door: the batch functions sit beside the one-change functions, which call them with one element. Rejected: a loop over the single command in the task (one commit per change, the cost the owner saw) and an atomic multi-ref push for claims (a new remote protocol).

### Load and time budget

One mix boot and one commit per call instead of one per change; a `priority` batch is one temporary worktree and one push.

### Complexity

O(changes) file reads and edits; one `git check-attr` call for the locks of a claim batch.

### Resource bounds

None new: the batch size is the command line's; each change is one small file or one ref.

### Recursion and re-entry

n/a; a call runs once, and a concurrent call meets the same git and steer rules as before.

### Failure and degraded mode

Fails closed: any refusal found before writing refuses the whole call and writes nothing; a refused commit restores every file. A claims remote that does not answer reports every change as before.

### Security and tenancy

None new: the actor check (`GATEHOUSE_ACTOR`) runs once for the call, as for one change.

### Public interface

`mix lagrange.loop hold|unhold|claim|release CHANGE...`, `priority CHANGE=N|none...`; `FileHold.hold/4` and `unhold/3` accept a list; `Priority.set_all/3`, `prepare_all/3`, `Steer.priorities/3`, `Claims.claim_all/4`, `release_all/5`. Compatible: every single-change call keeps its result.

### Observability

One output line per change; the commit carries one `Change:` trailer per change; the orchestrator act records the whole argument list.

### Second and third step

`pause --change` and `resume --change` may take several changes the same way once the orchestrator needs it.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/file_hold.ex:80`, `packages/lagrange_loop/lib/lagrange/loop/claims.ex:186`, `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1127`.
