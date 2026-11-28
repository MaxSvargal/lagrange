## Context

`Staging.prepush/3` takes `Verdicts.fetch(root, tree, "prepush")`: `ok`
stages, any other status waits for good, `nil` grades in a scratch
worktree and records the result (`staging.ex:283-319`). The verdict store
is the checkout's; the host stream is synced into it only by the hand-back
and by `mix gatehouse.verdicts.sync` (`gates/FR-050`). `VerdictClass`
already classes a red as code, env, load or lost.

## Goals / Non-Goals

**Goals:** the staging step and the host agree on one verdict per tree;
an overloaded Mac's red does not hold staging for good.

**Non-Goals:** a new store; a change to the host gate.

## Decisions

- **D1. Sync, then read.** With a seat configured, staging calls the sync
  of `gates/FR-050` for the head's tree before `fetch`. *Alternative:* read
  the host stream directly. Rejected: a second reader of a second store is
  the drift this change removes.
- **D2. Newest row wins.** `fetch` already returns the last row of a tree
  (`gates/FR-049`); a synced row is appended after the local red, so a
  later host `ok` decides with no new rule. The test pins it.
- **D3. An environment red is ungraded.** A scratch run whose findings
  `VerdictClass` puts in `env`, `load` or `lost` is recorded with status
  `ungraded`; `fetch` skips `ungraded` rows for the staging decision, and
  the step grades again after the existing backoff.
- **D4. The row's source in the line.** The wait line names `synced_from`
  or `local`, the first failed step and the row's time.

## Risks / Trade-offs

- [The seat is unreachable] -> the sync fails fast, the step reads the
  local store as today and the line says `local`.
- [A real defect classed `env`] -> it is graded again after the backoff;
  a second red classed `code` holds as today.

## Migration Plan

No data change. Existing local reds stay; the first sync after landing
appends any host row of the same tree, which then decides. Rollback:
revert; rows written meanwhile stay valid.

## Open Questions

None.

## Reuse record

- `mix gatehouse.verdicts.sync` (`gates/FR-050`) and `Gatehouse.Verdicts.fetch/3`.
- `Lagrange.Loop.VerdictClass` for the class of a red.
- The staging backoff of `coding-loop/FR-320`.
- Considered and not used: the host stream reader of `coding-loop/FR-361`;
  see D1.

## Forward review

### Related changes

- `record-one-verdict-per-tree`: required; its sync and its last-row rule
  are what this change reads.
- `prove-and-stage-a-products-main-on-the-platform`: stages from the
  stream for a product with no watch; unchanged.

### Options

Two-way door: one call before a read and one status value.

### Load and time budget

One ssh read of the seat's store per staging decision, only while the
head's tree has no `ok` row; seconds.

### Complexity

Constant per tick.

### Resource bounds

The sync appends at most the rows of one tree.

### Recursion and re-entry

None.

### Failure and degraded mode

Sync failure falls back to the local store and says so in the line.

### Security and tenancy

The sync uses the seat file's ssh host, as the hand-back does; no new
credential.

### Public interface

Verdict status `ungraded` for staging's own rows; new wait-line words.

### Observability

The wait line's source; `metrics` count of ungraded scratch reds.

### Second and third step

Once the green ref of `deployment/FR-258` is the only prepush, staging
reads that ref and the scratch run goes.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/staging.ex:280-319`,
`openspec/changes/record-one-verdict-per-tree/specs/gates/spec.md`.
