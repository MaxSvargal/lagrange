## Context

`Runner.overflowed/7` reads the partial note's `rest_tokens` and decides
continue, split or choose. A note with no number lands in split.

## Decisions

### D1. `blocked` is a field of the note, tested before the estimate

A non-blank `blocked` string wins over `rest_tokens`: the run keeps its diff
(`keep`), makes no stable part, and parks through `park_kept` with the ask
"blocked: task ID: TEXT". The overflow event records outcome `blocked` with
the text as its reason, so status counts it apart from split.

### D2. Progress text is no stable part

`stable/4` drops the change's own `tasks.md` from `stable_files`; none left
means no subtask and no commit.

### D3. The subtask follows its task's current line

`add_subtask/4` finds the task by id in the file it is about to write and
falls back to the recorded line only when the id is gone.

### D4. Closed sets for stored atoms

Each atom attribute lists the values its code writes: radii from `Config`,
loop outcomes from `Runner`, guardrail codes from `Guardrails`, units from the
metering record. Stored text is unchanged, so no migration.
