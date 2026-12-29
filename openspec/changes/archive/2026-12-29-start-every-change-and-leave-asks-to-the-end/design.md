## Context

Written on 2026-12-29, after the code landed in 551b18e7d31, from the proposal and that code; the change is still a draft. On 2026-12-22 the RESHER loop on 178 had 67 startable changes and started none: 4 of its 15 slots were held by runs that waited on asks, and their locks kept the others out.

## Decisions

- No lock at admission. Overlapping work meets at the serial landing, which already merges main into the branch.
- A task that needs an answer parks with its ask and the run goes on with the next task, so no slot waits for a person.

## Risks / Trade-offs

- Two changes can edit the same lines at once. The later one meets the conflict when main is merged into its branch, and pays for it there.

## Forward review

### Related changes

The proposal lists the open requirements this change supersedes: `coding-loop/FR-10465`, `coding-loop/FR-016`, `coding-loop/FR-10323`, `coding-loop/FR-2050` and `coding-loop/FR-10153`. SCR-001 of this change names the living text that still asks for the locks.

### Options

Two-way door: no data changes shape, so the locks could come back from history. Narrower locks were the other option; two open changes had narrowed them already, and the owner asked for none.

### Load and time budget

A start no longer derives a claim from a change's files. More runs start side by side, up to the slots the loop already has.

### Complexity

Code and settings leave; nothing is added but the drop of ignored build output in a base merge.

### Resource bounds

The slots and the host's admission bound the runs, as before.

### Recursion and re-entry

An answer starts a new run of the parked change; one ownership record per change keeps two runs off the same change.

### Failure and degraded mode

A base merge that conflicts only on ignored build output drops those paths and goes on. A harness fault whose gate already ran again parks its task and the run goes on.

### Security and tenancy

None: no tenant data is involved.

### Public interface

`loop: [shared_paths:, exclusive_paths:]` still load and are read by nothing.

### Observability

The metric `startable_changes_waiting_on_a_lock`, and the watch's own line of started and waiting changes.

### Second and third step

Carry the superseded requirements at the archive of the changes that hold them.
