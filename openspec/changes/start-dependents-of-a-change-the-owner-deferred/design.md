## Context

`deferred: WHEN` (`verification/FR-9168`) and `{later:}` (`verification/FR-9167`) exist, but a product's owner deferred whole changes with a person `hold:` in free text, and that holds every dependent.

## Decisions

- **The kind is a metadata key, `hold_kind:`**, beside `hold:` and `hold_by:`; only `scope` waives. Existing holds are classified by their words, so no product file has to change; an explicit `hold_kind:` of another word overrides the words.
- **Only the person's hold waives.** An orchestrator hold is operational, never a scope decision.
- **Task-level edges by name.** A dependent's open task stays held when its text names the held change as a whole word, which covers `{after: X}` and `{needs: X}` markers; the rest of its tasks are free. The task picker already skips held tasks through `Gatehouse.OpenSpec.Ready.held/3`.
- **`deferred: WHEN` is unchanged.** `verification/FR-9168` keeps a dependent waiting; this change reads holds only.
- **`rule: :archived` keeps every edge unmet**, so the graph check's ordering view is unchanged.
- **The record is an inbox item kept by `sync/3`**, one per dependent, so it is written once and closed when the hold is lifted; it is no ask and escalates to no one.

## Risks

- A dependent may start work that later turns out to need the deferred change; its tasks naming that change stay held, and the item names the waiver for the orchestrator.

## Forward review

### Related changes

- `defer-task-depth-and-whole-changes` (`verification/FR-9167`, `verification/FR-9168`): `{later:}` and `deferred: WHEN`; this change reads person holds beside them and leaves `deferred:` as it is.
- `hold-a-change-from-its-spec-file` (`coding-loop/FR-427`): the `hold:` and `hold_by:` keys this change gives a kind.
- `hold-only-the-tasks-a-dependency-touches` (`verification/FR-9123`): its `held/4` still decides for unmet edges; a waived edge holds only the tasks naming it.

### Options

Two-way door: deleting `hold_kind:` or the words from a hold puts the edge back; nothing is stored but one inbox item the next tick closes.

### Load and time budget

One regex over each open change's `hold:` per roadmap build, and one over each open task of a dependent with a waived edge; no file read beyond the tree already loaded.

### Complexity

O(changes + tasks of dependents x waived edges); today about 200 open changes.

### Resource bounds

No process, file or connection; the inbox sync is one read and batched writes per tick (`coding-loop/FR-10010`).

### Recursion and re-entry

None: the roadmap is pure and the sync is idempotent per tick.

### Failure and degraded mode

A hold misread as a scope deferral starts a dependent early; its tasks naming the held change stay held, and the inbox item names the waiver so the orchestrator can set `hold_kind:` to another word.

### Security and tenancy

n/a: reads the repository's own change metadata; no secret or tenant data.

### Public interface

The roadmap row and graph gain `starts_without`; the metadata key `hold_kind`; `Lagrange.Loop.Inbox.starts_without/2`. Existing keys and fields keep their meaning.

### Observability

Open `starts_without:` inbox items, one per dependent, in `mix lagrange.loop inbox`; the roadmap shows the dependent startable.

### Second and third step

`mix lagrange.loop hold` may take a kind; at 10x changes the cost stays linear.
