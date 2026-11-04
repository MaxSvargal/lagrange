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
- **Parallelism is not a field here.** What may run side by side is
  derived from the contracts (`infer-dependencies-from-contracts`).
  `stream:` groups related work for the view (a cost breaker per stream
  is deferred with `revert-a-red-base-and-stop-on-cost`), and
  `exclusive: true` is a person's override for a change no contract
  describes. A product may list its streams in
  `openspec: [streams:]` so a misspelled one is a finding.
- **"Planned" is defined once.** The approve command, the watch, the
  planner and the spec reviewer all ask whether a draft is planned; the
  answer lives in `verification/FR-1011` and in one function.
- **Findings, not a fix.** A cycle or a dangling dependency is the
  author's to settle; the task names it and the status check fails on it.

## Reuse record

- `Gatehouse.OpenSpec.Tree` and `Gatehouse.OpenSpec.Metadata`
  (`read-a-products-openspec-dialect`, `verification/FR-1024`), which
  reads `depends_on` as a list; today `Tree` keeps the metadata as raw
  text and `Status` reads only `^status:`, so a block list needs the
  parser first. RESHER renames its `x-` keys to these names once
  (`read-a-products-openspec-dialect`, Deferred).
- `Gatehouse.OpenSpec.ArchiveIndex` for archived names: archive folders
  are date-prefixed, so a folder name is not a change name.
- The status check's finding shape and `--fix` path for nothing new: the
  findings here have no automatic fix.

## Risks / Trade-offs

- **Prose with reasons is lost from the roadmap.** It moves to the
  proposals and specs it explains; the derived view links each change to
  its proposal.

## Enforcement

The task's output is tested per scenario over fixture trees; the cycle
and dangling findings are status check findings.

## Implementation decisions

- **`plan: ready` means "plan again"** (1.1). FR-1011 says a draft is
  planned when it holds its artifacts "and its metadata does not read
  `plan: ready`". `coding-loop/FR-017` gives the reason: `plan: ready`
  asks the watch for a new plan, and the merge of that plan clears it. So
  a draft that reads it is not planned yet, whatever files it holds.
- **The contract is `contract.yaml`** in the change folder, or the
  `proposed_contract:` path when set. A maintenance draft holds neither.
- **The predicates live in `Gatehouse.OpenSpec.Roadmap`**, as
  `planned?/3` and `maintenance?/3` over a tree change. S4's fixture sets
  `blast_radius: contained`, which the maintenance definition requires
  and its GIVEN leaves out.
  The module is `tier: :internal` until a package outside
  `gatehouse_openspec` (the approve command, the loop's watch) calls the
  predicates; `usage-rules.md` names them for those consumers.
- **A dependency resolves to an open id, then an archived name, then a
  number prefix** (2.1). `depends_on: ["12"]` names the change whose id
  starts with `12-`, open first, then archived; anything else that names
  no change is dangling and does not hold a change back from its wave
  (2.2 reports it). The archived names are the archive index's `change`
  column, or, with no index, the folder names less their date prefix.
- **A change in a dependency cycle, or depending on one, has no wave.**
  The text lists it under "no wave"; the JSON gives `wave: null`.
- **States follow the status.** A `draft` (or a change with no status) is
  `draft to plan` or `planned, waiting for approval` by `planned?/3`; any
  other open status reads `<status>, startable` with no open dependency,
  else `<status>, waiting on <ids>`.
- **A milestone waits on the changes it marks and every open change they
  depend on**, sorted by id; it is reached when that set is empty.
- **The graph findings are `change dependencies` and `change stream`**
  (2.2) in `Gatehouse.OpenSpec.Status`, which reads the graph from
  `Roadmap.graph/2`, so the check and the roadmap resolve a dependency
  one way. A cycle is named once, from its least id, as "B depends on C,
  C depends on B". `streams:` unset accepts any stream.
- **JSON is `JSON.encode!/1` of the map `build/2` returns**, so `waves` in
  the JSON and in the one-line list come from one value.

## Open Questions

None.
