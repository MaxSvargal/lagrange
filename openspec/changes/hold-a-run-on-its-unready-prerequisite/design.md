## Context

A coder that finds its prerequisite missing ends the turn with a note. With a `blocked` object of kind `waits_on_task` or `waits_on_change` the runner already holds the run (`coding-loop/FR-779`) and lifts it when the prerequisite reaches the base (`Blocked.lift/2`, each watch tick). Without one, the run parks on an ask, the ask is answered with "make no edit" and the run resumes: a turn that edits nothing, as often as the ask is answered.

## Decisions

- **D1. `waits_on` rides on the existing wait.** `Blocked.read/1` reads a note's `waits_on` as the wait it names, so the check of `coding-loop/FR-780`, the hold, its lift and the dependants' skip (`coding-loop/FR-1984`) are the ones a `blocked` wait has; `CHANGE#ID` names another change's task. A `blocked` object wins over `waits_on`.
- **D2. The fallback keys on content, not commits.** The second stop with no edit holds on `base:DIGEST PATH...`, DIGEST the `git ls-tree` of the task's paths at the base (the base tree when the task names none). A base move that leaves those files alone does not lift it, so the loop stops resuming on unrelated landings. One query reads the task's last `stopped` event; its data now holds `edited` and `base_hold`.
- **D3. `:hold` clears the ask.** The action's description already says "with no ask"; the stale ask of an earlier park hid the run from `Blocked.held/1`, so its hold never lifted. The fix is in the action, for every hold.
- **D4. The metric rides on the vitals entry.** Each clock window counts the coder turns and the no-edit turns of the hour before it with two `Ash.count` calls on the `events_repo_root_kind_inserted_at_index`, and stores them in the entry; `metrics --no-edit` reads the entries of `--days N` (default 1). The 2 h share is two more counts in the same pass; the item `no_edit_turns` is opened, revised and closed as `plan_horizon` is.

## Risks / Trade-offs

- [A task whose only prerequisite is outside the files it names stays held after the prerequisite lands] -> the hold lifts on any change to the base tree when the task names no path; a task that names paths lifts once those change, and `status` names the hold so the orchestrator can withdraw it.
- [The 25% item opens on one no-edit turn of one] -> no minimum sample: the item is cheap, and the orchestrator closes it by reading the stop notes.

## Forward review

### Related changes

`wait-for-a-prerequisite-on-the-base-without-a-turn` (`coding-loop/FR-713`, `FR-714`, approved, unstarted) keeps a task from starting before its prerequisites are on the base; this change holds a run that started anyway. `heal-the-loops-own-stalls` and `treat-a-machine-fault-as-the-machines` own the `env:` holds this change leaves alone.

### Options

Two-way door: each edit reverts alone. Rejected: a new steward rule that holds instead of answering (the settle pass already holds a named open task; the fallback covers the rest without parsing free text); a per-hour SQL `GROUP BY` (raw SQL is refused by `source_rules`; the vitals clock already ticks hourly).

### Load and time budget

Per stop with no edit: one `git ls-tree` and one indexed query. Per vitals window: four `Ash.count` calls bounded to 2 h. Per lift pass: one `git ls-tree` per `base:` hold.

### Complexity

No new process, table, setting or option; one schema field, one hold kind, one ledger figure, one item key, one command flag.

### Resource bounds

Every read takes a key and a window: the last `stopped` event of one task, the turns of the last 2 h, the vitals entries of `--days`.

### Recursion and re-entry

A lifted hold withdraws the run and the watch starts the task again; if it stops twice more with no edit on the new content it is held again.

### Failure and degraded mode

When git cannot read the base content no `base:` hold is placed and the stop parks on its ask as before; a hold whose content cannot be read at the lift stays until it can.

### Security and tenancy

Reads only the loop's own repository and store; no person's data.

### Public interface

`Blocked.base_hold/3`, `Blocked.repeat?/4`, `Vitals.no_edit_hours/2` (internal tier); the note field `waits_on`; `mix lagrange.loop metrics --no-edit [--days N] [--json]`.

### Observability

The hold is a `verdict` event `held` with `blocked_kind` `no_edit` or the wait's kind; `status` prints one line per prerequisite; each vitals entry holds `no_edit_turns`; the item `no_edit_turns` names the share.

### Second and third step

Let the steward's rule `waits_on_task` hold instead of answering "make no edit", and teach the picker of `coding-loop/FR-713` to read `waits_on` of earlier stops.
