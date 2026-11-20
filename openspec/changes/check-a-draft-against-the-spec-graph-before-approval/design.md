## Context

See proposal.md, Why. `Gatehouse.OpenSpec.Tree` loads the living specs and
every open change once; the checks that read it are separate modules
(`Citations`, `DependencyMet`, `Chains`, `Guards`, `InferredDependencies`,
`Related`) that each return findings for the whole tree. `Approve` approves
by name with a rule trailer (`{:rule, rule}`), refuses an agent actor and
asks a person for a guard. The overlap finder of `verification/FR-1137` is
approved and not yet built. The steward approves nothing today; its
policy entries act on verdict-stream triggers.

## Goals / Non-Goals

**Goals:** one command whose verdict an approver (person, orchestrator or
steward) can act on; the problems of meaning caught in the spec; a blocked
draft split, not held whole.

**Non-Goals:** a second dependency or citation engine; a model in the path
of a deterministic finding; approving what a person must approve.

## Decisions

- **D1. A facade over the existing checks.** `GraphCheck.run(tree, change)`
  loads the tree once, calls each existing check scoped to the change, and
  maps its findings to the kinds of `verification/FR-1343`. Only
  `stale_delta`, contradictions, placement and the split are new code.
  *Alternative:* fold all of them into `Approve`. Rejected: the sweep of
  `coding-loop/FR-566` and the split need the findings without approving.
- **D2. Stale is by commit, not by text.** For each MODIFIED or REMOVED
  block, the commit that last touched the delta is found by `git log -1`
  on the delta file; a commit after it on the base that changed the
  living requirement's block makes the delta stale. Comparing texts alone
  would flag every intended edit.
- **D3. Contradictions: deterministic candidates, a model's verdict.**
  Candidates come from shared backticked tokens (commands, settings,
  events, outcomes) and the top 5 of `Related` by words; the pair count is
  bounded by 20 per requirement, nearest first. The judge is one
  constrained model call per pair through the steward's model access with
  a fixed answer form (verdict and one quote per side); a quote not found
  in its text makes the answer `unsure`. The cache is a file under the
  tree's `.gatehouse/` keyed by both texts' hash. *Alternative:* rules
  only (opposite modal verbs on one token). Rejected: too many false
  pairs on the two known contradictions, which differ in wording.
- **D4. Placement by namespace and capability owner.** The platform's
  namespaces and its capability list come from the platform's
  `.gatehouse.exs`, which a product reads through its dependency; the
  product list of the platform comes from the platform's settings. No word
  list of "generic" terms.
- **D5. The split is a graph cut.** Requirements named by a blocking
  finding, and those that cite them, form B; the rest form A. Tasks follow
  their cited ids; a task citing both goes to B. `--write-split` writes
  `<change>-a` and `<change>-b` by the same writer `openspec new change`
  uses, moves the files, and keeps ids, so no `id_next` runs.
- **D6. The steward approves through `Approve`.** The policy entry
  `approve_clean` runs the graph check, then
  `Approve.approve(root, [name], by: {:rule, "graph-clean"}, trailers: [{"Base", sha}])`.
  The `:runner` actor is the steward's, which `Approve` already allows by
  a rule; a guard and `critical` are refused before the call. The sweep
  keys reported findings by change, kind and ids in the steward's state.

## Risks / Trade-offs

- [The model judges wrongly] -> `contradicts` blocks only the automatic
  path and names the quotes, so a person sees why; `unsure` never blocks a
  person; the cache keeps a judgment stable until either text changes.
- [Auto-approval lets a wrong spec through] -> only a draft with no
  finding of any kind, not `critical`, outside the deny list; the revert
  rate is the proposal's metric.
- [A split loses a cross-reference] -> the cut moves every citing
  requirement into B, and both parts validate strictly before they are
  written.

## Migration Plan

Run the graph check by hand over every open change (task 4.1), record the
findings, then turn on `approve_clean` in the steward's policy. Rollback:
remove the entry; the command stays as a read-only check.

## Reuse record

- `Gatehouse.OpenSpec.Tree`: one load for every check.
- `Gatehouse.OpenSpec.Citations` (`verification/FR-1018`), `DependencyMet`
  and the backed edges (`verification/FR-1293`, `FR-1294`), `Chains`
  (`verification/FR-1295`), `Guards` (`verification/FR-1188`): called, not
  copied.
- The overlap finder of `verification/FR-1137`: called once built.
- `Gatehouse.OpenSpec.Related` (`verification/FR-1306`): the word ranking
  of candidates.
- `Gatehouse.OpenSpec.Approve` with `{:rule, rule}` and `trailers:`: the
  steward's approval.
- `Lagrange.Loop.Steward` policy, budget, digest and audit: the entry and
  the sweep.
- `testing/FR-1204` of `flag-a-product-copy-of-the-framework`: flags a
  product's copy of a framework file in code; placement here is the same
  rule one step earlier, in the spec. Not reused as code: it reads files,
  not requirements.

## Forward review

### Related changes

- Builds on `give-each-capability-an-owner`,
  `answer-forward-questions-before-approval` and
  `steward-the-loop-host-by-a-written-policy`.
- Related: `approve-small-work-by-a-standing-rule` (approves maintenance
  drafts by rule; this adds a rule for any clean draft),
  `take-product-proposals-through-intake-branches` (where a `generic` part
  goes), `flag-a-product-copy-of-the-framework` (the same line in code).
- `keep-each-seat-full-of-coding-sessions` can list `approve_clean` as a
  refill entry.

### Options

One-way door: an approval by rule moves a contract into force; the rule
name and its conditions are what a person audits later.

Criteria, in order: no wrong approval; one verdict for every approver;
reuse of the existing checks; bounded model cost.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Facade over the checks plus stale, contradiction, placement, split (reuse the checks by name) | one module, one task, one steward entry | O(changes x candidates) model calls, cached | model misjudges a pair | ~700 |
| B. Deterministic only, no contradictions | the facade without D3 | linear | the two known contradictions pass | ~450 |
| C. A model reads each whole draft against the specs | one prompt | the whole spec per draft | unbounded cost, unquoted verdicts | ~200 |
| Choice | A | | | |

Switch if: the model's `contradicts` verdicts are overturned by a person
more than once in 10, counted from the digest.

### Load and time budget

The tree loads in about the time `mix openspec.check` takes today; the
check adds one pass per change. A model call per new pair only; at most 20
pairs per requirement. Target under 60 s per draft with a warm cache, to
be `MEASURED` by task 4.1.

### Complexity

O(R x C) candidate pairs, R requirements of the change, C bounded to 20.

### Resource bounds

No process; one cache file, one entry per judged pair; the sweep runs
once per base move.

### Recursion and re-entry

An approval moves the base only when committed, which triggers one sweep;
the sweep approves nothing, so it does not re-enter.

### Failure and degraded mode

No model: pairs are `unjudged`, which blocks only the automatic path. A
check module that crashes is one blocking finding naming it.

### Security and tenancy

n/a: specs only; the model sees requirement text, no secrets.

### Public interface

New: `mix gatehouse.openspec.graph_check [--json] [--write-split]`, the
steward entry `approve_clean`, the trailer value `graph-clean`. Unchanged:
`mix gatehouse.openspec.approve`.

### Observability

The decision log's `graph-clean` rows, the digest's findings, and the
proposal's revert rate.

### Second and third step

The orchestrator's review of a draft reads the same JSON. At 10x drafts the
cache keeps model calls to the changed pairs.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex`
(`trailers/2`, `{:rule, rule}`), `citations.ex`, `dependency_met.ex`,
`chains.ex`, `guards.ex`, `related.ex`.
