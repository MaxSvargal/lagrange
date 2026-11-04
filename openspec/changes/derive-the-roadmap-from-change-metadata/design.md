## Context

`gatehouse_openspec` already reads every change's metadata through the
product's dialect (`Gatehouse.OpenSpec`, `mix gatehouse.openspec.status
--list`). A roadmap is a view over the same data: an order, a state and
the rules for parallel work.

## Decisions

- **The metadata is the one source.** A view that is derived on demand
  cannot drift; a committed one can, and RESHER's did. Alternative: commit
  the rendered file and check it in the gate. Rejected: every change's
  metadata edit would then touch a second file, and merges of parallel
  changes would conflict on it.
- **Waves are dependency layers.** Wave 0 holds open changes whose
  dependencies are all archived; wave n holds those whose latest open
  dependency is in wave n-1. A hand-assigned wave is a second copy of
  `depends_on`.
- **Parallelism is two fields, not prose.** `stream:` covers "one writer
  of this register at a time" and "these run one after another";
  `exclusive: true` covers "this change goes alone". A product may list
  its streams in `.gatehouse.exs` so a misspelled one is a finding.
- **Findings, not a fix.** A cycle or a dangling dependency is the
  author's to settle; the task names it and the status check fails on it.

## Reuse record

- `Gatehouse.OpenSpec`'s change tree, metadata reader and dialect
  (`read-a-products-openspec-dialect`).
- The status check's finding shape and `--fix` path for nothing new: the
  findings here have no automatic fix.

## Risks / Trade-offs

- **Prose with reasons is lost from the roadmap.** It moves to the
  proposals and specs it explains; the derived view links each change to
  its proposal.

## Enforcement

The task's output is tested per scenario over fixture trees; the cycle
and dangling findings are status check findings.

## Open Questions

None.
