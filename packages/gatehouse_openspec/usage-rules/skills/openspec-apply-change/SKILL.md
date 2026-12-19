---
name: openspec-apply-change
description: Implement tasks from an OpenSpec change. Use when the user wants to start implementing, continue implementation, or work through tasks.
allowed-tools: Bash(openspec:*)
license: MIT
compatibility: Requires openspec CLI.
metadata:
  author: openspec
  version: "1.0"
  generatedBy: "1.11.0"
---

Implement tasks from an OpenSpec change.

**Store selection:** If the user names a store (a store is a standalone OpenSpec repo registered on this machine) or the work lives in one, run `openspec store list --json` to discover registered store ids, then pass `--store <id>` on the commands that read or write specs and changes (`new change`, `status`, `instructions`, `list`, `show`, `validate`, `archive`, `doctor`, `context`, `schemas`, `view`). Once selected, treat `--store <id>` as sticky for the rest of the workflow. Every unscoped example of those commands below is shorthand: before running it, append the flag. For example, run `openspec status --change "<name>" --json --store "<id>"`, not the unscoped form shown below. Other commands do not take the flag. Hints printed by commands already carry the flag; keep it on follow-ups. Without a store, commands act on the nearest local `openspec/` root.

**Input**: Optionally specify a change name (e.g., `/openspec-apply-change add-auth`). If omitted, check if it can be inferred from conversation context. If vague or ambiguous you MUST prompt for available changes.

**Steps**

1. **Select the change**

   If a name is provided, use it. Otherwise:
   - Infer from conversation context if the user mentioned a change
   - Auto-select if only one active change exists
   - If ambiguous, run `openspec list --json` to get available changes and ask the user to select one

   Always announce: "Using change: <name>" and how to override (e.g., `/openspec-apply-change <other>`).

2. **Check status to understand the schema**
   ```bash
   openspec status --change "<name>" --json
   ```
   Parse the JSON to understand:
   - `schemaName`: The workflow being used (e.g., "spec-driven")
   - `planningHome`, `changeRoot`, and `actionContext`: planning scope and edit constraints
   - Which artifact contains the tasks (typically "tasks" for spec-driven, check status for others)

3. **Get apply instructions**

   ```bash
   openspec instructions apply --change "<name>" --json
   ```

   This returns:
   - `contextFiles`: artifact ID -> array of concrete file paths (varies by schema - could be proposal/specs/design/tasks or spec/tests/implementation/docs)
   - Progress (total, complete, remaining)
   - Task list with status
   - Dynamic instruction based on current state
   - Optional `context`: current required project instruction input from the selected root
   - Optional `operationGuidance`: current advisory guidance for apply

   **Handle states:**
   - If `state: "blocked"` (missing artifacts): show message, suggest using `/openspec-continue-change` (if it is not installed, run `openspec status --change "<name>" --json` to see the next artifact and `openspec instructions <artifact-id> --change "<name>" --json` for how to create it)
   - If `state: "all_done"`: congratulate, suggest archive
   - Otherwise: proceed to implementation

   Treat `context` as a required prompt-level input. Read and consider it, and
   apply relevant project facts, conventions, and constraints while implementing.
   Treat `operationGuidance` as optional additive advice. Read and consider every
   entry, and follow entries that are applicable and compatible with the built-in
   workflow.

   Keep both fields separate from CLI-returned state, missing artifacts, tasks,
   progress, `contextFiles`, and the built-in `instruction`. They are not
   evidence of task completion, do not replace the built-in instruction, and do
   not permit bypassing a blocked state. If context conflicts with the built-in
   instruction, an explicit user choice, or a CLI-controlled value, report the
   conflict and preserve the controlling value. If guidance is inapplicable or
   conflicts with those controlling inputs, do not follow it and explain why.
   These are prompt-level behavior contracts, not enforceable checks.

4. **Read context files**

   Read every file path listed under `contextFiles` from the apply instructions output.
   The files depend on the schema being used:
   - **spec-driven**: proposal, specs, design, tasks
   - Other schemas: follow the contextFiles from CLI output

   Do not copy `context` or `operationGuidance` verbatim into implementation
   files or planning artifacts unless the user separately asks for that content.

5. **Show current progress**

   Display:
   - Schema being used
   - Progress: "N/M tasks complete"
   - Remaining tasks overview
   - Dynamic instruction from CLI

6. **Implement tasks (loop until done or blocked)**

   For each pending task:
   - Show which task is being worked on
   - Make the code changes required
   - Keep changes minimal and focused
   - Mark task complete in the tasks file: `- [ ]` → `- [x]`
   - Continue to next task

   **An open choice: decide, record the choice in the closing note, go on.**
   - Task is unclear → take the reading the spec and the code support best, name it and its source in the closing note
   - Implementation reveals a design issue → finish the task as specified and name the artifact update in the closing note
   - A task needs work beyond what the spec and tasks describe → do the specified work, never drop, narrow, defer or accept exceptions to it, and name the added scope in the closing note (advisory: how a closing note reads is a judgement the reviewer makes)
   - Error encountered → fix it; a check you cannot run here is the runner's
   - Only a blocker of `lagrange-lane-protocol`'s escalation or wait kinds stops a task: change nothing and set `blocked` with its `kind`, `on` and `evidence`
   - User interrupts

   Every turn ends with an edit or a `blocked` note with its `kind`; a turn that only reads and plans is a wasted turn.

   **Test rung.** Before writing the test of a task, pick the highest rung of
   the test ladder that fits (skill `lagrange-test-kit`, "The ladder"): derived
   by the kit, else a declaration and a property, else an example table
   (`use Lagrange.Examples, for: {Resource, :action}`) with numbers from the
   spec, else the kit's compact case, and plain ExUnit only with the reason in
   the file's `# protects:` or `# guards:` header. Write the rung the task names.

   **Task record.** When `.gatehouse.exs` sets `openspec: [tick_requires:]`,
   the `task_ledger` step refuses a tick whose task lacks those lines.
   Before ticking a task, or before ending a turn in which the loop's
   runner ticks it, write them under the task line, indented, each path a
   file in the tree:

   ```
   - [x] 2.2 Refuse a stale lease
     Fault-injection: lib/app/lease.ex:41 -- skip the expiry check
     Caught-by: test/app/lease_test.exs:18 -- "refuses a stale lease" fails
   ```

   **Tiers.** Each open task line carries `{tier: gate|mechanical|standard|deep}`,
   which picks the model of its turn from the `loop: [tiers:]` table: `gate`
   runs on the runner with no model, `mechanical` on haiku at medium effort,
   `standard` on sonnet at medium, `deep` on opus at high. A `gate` task has a
   `Verify:` line whose backticked commands are only `mix` tasks the checkout
   defines or `openspec validate`, with plain arguments (no `&&`, `;`, pipe,
   redirection or substitution); any other text goes to a `mechanical` turn.
   A task whose check fails twice moves one tier up. Tasks of one tier sit
   next to each other when order allows, since a tier change ends a batch.
   `mix gatehouse.openspec.tier CHANGE` assigns the markers a change lacks.

   **Thin tasks and the brief.** A task that is not `{no-behavior:}`, `gate` or
   `mechanical` names the files it touches (in backticks) and the scenario ids
   it proves; without them readiness warns `:thin`. When the loop picks a thin
   `{tier: deep}` task (not in a `critical` change, no guarded path), one
   `brief` turn on the planner entry first appends the files, functions and
   scenario ids to the task's text and re-tiers it `standard`, or keeps `deep`
   with `{briefed: REASON}`. Write `{briefed: REASON}` yourself to keep a thin
   task on `deep` unbriefed. The runner keeps a brief only when it changed
   that task alone and dropped no word; the edit stays uncommitted and lands
   with the task's own commit. `loop: [brief: false]` turns the brief off.

   **Reviewer by tier.** A change whose tasks all last ran at `gate` or
   `mechanical`, not `critical`, is reviewed on `loop: [models:
   [light_reviewer:]]` (sonnet at medium by default, never on the `mechanical`
   model); any other change takes the reviewer its highest tier picks.

   A task that changed no behaviour carries `{no-behavior: <reason>}` on its
   line instead. `mix gatehouse.openspec.task CHANGE ID --record` runs the
   same check on that task as if it were ticked and exits 1 on a finding.

   **Scenario keys.** Before ticking a task whose delta spec has
   `#### Scenario: ... {#<cap>/FR-xxx/Sn}` headings, key a test to each
   scenario id with `@tag scenario: "<cap>/FR-xxx/Sn"`. Once the change is
   archived, `mix gatehouse.openspec.check` catches the misses:
   - `scenario links`: a living scenario with no keyed test, or a key naming
     no real module or function. Key the test or fix the key.
   - `obligation lock`, when `.gatehouse.exs` sets `openspec: [lock:]`: a
     requirement differs from its row in that file. Rows come from archiving:
     after `openspec archive`, run `mix gatehouse.openspec.lock --write` and
     commit the lock with the archive.

7. **On completion or a blocker, show status**

   Display:
   - Tasks completed this session
   - Overall progress: "N/M tasks complete"
   - If all done: suggest archive
   - If blocked: the `blocked` note's `kind`, `on` and `evidence`

**Output During Implementation**

```
## Implementing: <change-name> (schema: <schema-name>)

Working on task 3/7: <task description>
[...implementation happening...]
✓ Task complete

Working on task 4/7: <task description>
[...implementation happening...]
✓ Task complete
```

**Output On Completion**

```
## Implementation Complete

**Change:** <change-name>
**Schema:** <schema-name>
**Progress:** 7/7 tasks complete ✓

### Completed This Session
- [x] Task 1
- [x] Task 2
...

All tasks complete! You can archive this change with `/openspec-archive-change`.
```

**Output On a Blocker**

```
## Implementation Blocked

**Change:** <change-name>
**Progress:** 4/7 tasks complete
**Blocked:** <kind> on <task or change> - <evidence>
```

**Guardrails**
- Keep going through tasks until done or blocked
- Always read context files before starting (from the apply instructions output) (advisory: how a closing note reads is a judgement the reviewer makes)
- If a task is ambiguous or reveals an issue, decide, record the choice in the closing note, go on
- Keep code changes minimal and scoped to each task
- Update task checkbox immediately after completing each task
- Fix errors; only an escalation or wait kind is a blocker
- When a task needs work beyond what the spec describes, do it and name the added scope in the closing note - never silently narrow, defer, or simplify away specified behavior (advisory: how a closing note reads is a judgement the reviewer makes)
- Only mark a task `- [x]` when its specified behavior is fully implemented, not when it is partially done or deferred
- Use contextFiles from CLI output, don't assume specific file names
- Do not use context or operation guidance as proof that a task is complete
- Apply relevant project context; report conflicts with controlling workflow inputs
- Consider every guidance entry; explain any inapplicable or conflicting advice
- Do not copy runtime context or operation guidance into implementation files or planning artifacts
- Preserve CLI-controlled blocked/ready/all-done behavior and completion criteria

**Fluid Workflow Integration**

This skill supports the "actions on a change" model:

- **Can be invoked anytime**: Before all artifacts are done (if tasks exist), after partial implementation, interleaved with other actions
- **Allows artifact updates**: If implementation reveals design issues, name the artifact update in the closing note - not phase-locked, work fluidly
