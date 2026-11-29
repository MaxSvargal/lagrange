## Context

The reachability gate builds the compiled call graph of the product
(xref), walks from every entry point to every Ash action, then checks all
rows. RESHER runs it in `mix prepush`. The generic port is a draft on a
lane branch whose design keeps it out of `mix precommit` for cost.

## Goals / Non-Goals

**Goals:** a lane sees the reachability findings it causes before it
hands back.

**Non-Goals:** new rules; dropping the full walk.

## Decisions

- **D1. Scope by the diff.** Targets are the actions declared in, and the
  entry points defined in, modules whose source files the diff touches,
  plus the rows the diff adds or edits. The walk still uses the whole
  call graph, which xref builds incrementally after a compile, so a new
  caller in an untouched module is seen. *Alternative:* run the full walk
  at precommit with a cache. Rejected: a cold cache on a fresh lane costs
  the full walk.
- **D2. A budget, then defer.** Past 60 seconds the step stops and reports
  `skipped: budget`; the full walk still runs at prepush, so nothing is
  lost but time.
- **D3. Same findings, same words.** The incremental mode calls the full
  gate's check functions on the scoped targets; it adds no rule.

## Risks / Trade-offs

- [An edit removes the last caller of an action in an untouched module] ->
  the removed caller is in a touched module, so its callees are targets:
  D1 adds the callees of every function the diff deletes or changes.
- [The budget is hit on every commit of a large lane] -> the step says so
  and prepush still catches it; the metric shows it.

## Migration Plan

A new step in the commit gate, off for a product with no reachability
configuration. Rollback: drop the step.

## Open Questions

- Should this change wait for `prove-each-action-reachable-by-a-person`
  to be approved, or first add the mode to RESHER's own gate? Options:
  (a) depend on the generic gate and add the mode there; (b) add it to
  RESHER's gate now. Recommended: (a). By the owner's rule a generic
  capability is built in Lagrange, and RESHER's `tools/` takes nothing
  new. The dependency is not in `depends_on` because that change is not
  on main yet; add it when it lands.

## Reuse record

- The reachability gate's walk and row checks (D3).
- `mix xref` and the compile manifest for the call graph.
- The diff against the base from `Gatehouse.Base`.

## Forward review

### Related changes

- `prove-each-action-reachable-by-a-person` (branch only): the gate this
  change adds a mode to. Not in `depends_on` until it is on main.

### Options

Two-way door: one gate step that can be dropped.

### Load and time budget

Under 60 seconds by construction; the xref graph is already built by the
compile the commit gate runs.

### Complexity

O(targets x reachable call graph from their entry points).

### Resource bounds

The step's budget.

### Recursion and re-entry

The walk keeps a visited set.

### Failure and degraded mode

A failure to build the graph reports `skipped: graph` and defers to
prepush.

### Security and tenancy

n/a.

### Public interface

One commit gate step; a `skipped:` note.

### Observability

The step's wall time in the verdict; the count of `skipped: budget`.

### Second and third step

The same diff scope can serve other whole-tree walks in the commit gate.

### Grounding

`git show 84fa49b0e:openspec/changes/prove-each-action-reachable-by-a-person/proposal.md`
(its Non-Goals).
