## Context

ADR 0014 (`openspec/adr/0014-derive-verification-from-declarations.md`)
decides the frame: verification derived from declarations by default, a
short declaration for the remainder, a falling ceiling for hand tests, and
the same rule for contracts, examples, architecture rules and lane claims.
Its Grounding section holds RESHER's counts at `67ba0cbf`.

What exists on the base `0d7a4bad5`:

- `Lagrange.Examples` in `packages/lagrange_engine/test_kit/`: companions,
  tables, base examples, derived access and transition refusals, outcome
  and sequence properties, one property profile.
- `LagrangeTestKit.TenantIsolation`, `LagrangeTestKit.Seed`,
  `LagrangeTestKit.Tiers`, `mix lagrange_test_kit.untested_actions`.
- `Lagrange.Resource.Verification` (`outcomes`, `ensures`, `untested`,
  `state`, `transition`) and `Lagrange.Verification.Runtime` (modes
  `:assert` and `:record`).
- `Lagrange.Engine.Flow.Checks`: step `requires`, `ensures`, `invariant`.
- `Gatehouse.Bookkeeping` kinds (keyed, register, lock, ledger) with
  `# change:` tails; `Gatehouse.SourceRules`.
- The boundary compiler on every package (`verification/FR-088`).
- `Lagrange.Loop.Locks` (`shape:`, `migration`, `exclusive`) and
  `Lagrange.Loop.Claims` (`refs/claims/<change>`).

The sibling draft `derive-a-products-tests-from-its-declarations` (lane
`testkit-ext`, untracked there) is the resource DSL's first kit in this
anatomy. This change depends on it in its tasks, not in `depends_on`,
because it is not yet in any base this change can see.

## Goals / Non-Goals

Goals: one anatomy every DSL package fills; an inventory that finds an
uncovered fact; every derived checker proven by a mutant; a harness that
removes the threading boilerplate; selection by declaration; a ceiling on
hand tests; action contracts as one declaration with their property;
examples in DSL docs; architecture rules as checks; lanes that cannot
overlap.

Non-Goals: as the proposal lists them.

## Decisions

### 1. The anatomy is a behaviour in `lagrange_test_kit`

Every DSL package already depends on `lagrange_test_kit` in test, and the
test kit depends only on `gatehouse`. A behaviour there adds no edge.
Callbacks: `extensions/0`, `verifiers/1`, `generators/1`, `laws/1` (each
`%{key, requirement, mutant, run}`), `facts/1` (the inventory entries of a
module), `custom/1` and `ceiling/0`. Discovery: the kits check and the
inventory task list loaded modules implementing the behaviour, as
`Gatehouse.SourceRules` does for its rules. This revives the law-kit
contract that `ship-conformance-kits-with-dsl-packages` deferred; its
condition (a third declaration-backed kit and more than two kits per
resource) is met by the sibling.

### 2. Stage 1 wraps what exists, report-only

The first stage adds the behaviour, the inventory task and one kit:
`lagrange_resource`'s, over the derivations that already run
(`verification/FR-013`, `FR-014`, `FR-016`, `FR-018`, `FR-059`,
`testing/FR-038`, `FR-296`, `FR-1086`). Nothing fails a product. It lands
alone and gives the first numbers: facts, covered facts and `custom` per
declaration on Lagrange's fixtures and on RESHER.

### 3. Scope, not ambient process state

Ash 3 has no process-level actor or tenant, and a process dictionary would
break async tests that spawn. `Ash.Scope` with `Lagrange.Scope`
(`Ash.Scope.ToOpts`) is the Ash way: one `scope:` per call. The case
builds it from tags; `:system` is the only route to `authorize?: false`,
so the 435 bypasses in RESHER become a visible actor kind.

### 4. The world is the product module's, in the template database

The product module of the sibling (`tenant/1`, `actor/2`,
`tenant_state/2`, `actor_kinds/0`, `tenant_states/0`) is the world's
declaration. It is built into the tier's template (`testing/FR-078`,
`testing/FR-921`) under a digest of the product module, accounts and
tenancy resources and migrations. Tests read it and write only in a tenant
of their own, so async tests never contend.

### 5. Pairwise real calls in precommit

The sibling makes one real call per action and decision in precommit. A
strength-2 covering array (IPOG, Lei et al. 2007) over actor kind, tenant
state, row state and input class catches every two-factor interaction at a
cost that grows with the log of the cell count. The array is computed by a
deterministic greedy pass with a fixed seed, so a run is reproducible.
Prepush keeps every cell.

### 6. Laws are declarations in the `verification` section

`commutes`, `conserves` and `compensates` sit beside the sibling's
`idempotent` and `inverse` and the invariants of `declare-invariants-once`.
Each is a metamorphic relation (Chen et al. 2018): two runs whose results
must relate, so no expected value is needed.

### 7. `draw/1` extends the table, not a new DSL

`verification/FR-015` tables already carry `given`, `input`, `expect` and
the outcome. A drawn field turns the row into a property with the row's
key; a failure prints a row in the same syntax. No second test language.

### 8. Contracts: one runtime path, a product-chosen production mode

`requires` on an action is added to `Lagrange.Resource.Verification` and
runs through `Lagrange.Verification.Runtime.check/5` before the action's
changes, as a before-action change. `ensures` gains the record before the
write (the changeset's `data`). The runtime gains `:refuse`: inside the
action's transaction it raises a field-free `Ash.Error` that rolls back;
the error names the check and carries `blame: :caller` for a `requires`
and `blame: :action` otherwise. Dev and test always run `:assert`. The
mode is read from `config :lagrange_resource, Lagrange.Verification.Runtime`:
`mode:` when set (`:production` reads the production mode, for tests of it),
else `:assert` where the package is compiled for dev or test, else
`production: :record | :refuse` and `overrides: %{subject => mode}` of the
same config (SCR-003).

### 9. Examples and doctests through Spark and ExUnit

Spark already renders `examples:` into DSL docs and cheat sheets
(`spark.cheat_sheets`, `testing/FR-294`). The step walks each public
extension's sections and entities through `Spark.Dsl.Extension` and fails
on an empty list. The usage-rules part is the cheat sheet between markers.
The doctest purity check reads the module's compiled calls (xref) for
repo, Ash, process, clock and file calls.

### 10. Domain boundaries through the boundary library

The boundary library already runs on every package. The generator writes
`use Boundary, exports: [...]` into each domain module with its code
interface resources; the preset turns on the boundary compiler in products
(`verification/FR-088` for products). Existing crossings are listed once
as opt-outs.

### 11. Rule lines name their check

A rule line ends with `(check: NAME)` or `(advisory: REASON)`. Names
resolve against gate step ids, `Gatehouse.SourceRules` rule names, Spark
verifier modules and Boundary. A keyed, down-only ledger per file holds
today's unchecked counts, so the gate never fails on history.

### 12. Claims from the change, checked at every start

`Locks.of_change/3` adds `path:` and `req:` locks read from `tasks.md`
(the task paths the scheduler already parses, `Lagrange.Loop.Schedule`)
and the spec deltas (MODIFIED, REMOVED, RENAMED headings). The claim ref
holds the lock list, so the watch on another host compares it. The claim
command, the watch and the lane start command
(`start-and-hand-back-a-lane-by-command`) call one `Claims.check/2`.

## Reuse record

| Candidate | Found | Adopted |
|---|---|---|
| `Lagrange.Examples` (`lagrange_engine/test_kit`) | tables, derived refusals, properties | yes: the kits wrap it; `draw/1` extends its rows |
| Sibling `derive-a-products-tests-from-its-declarations` | product module, matrix, lock, refusals, laws, `hand_lines.ceiling` | yes: built on, not restated |
| `Ash.Generator`, StreamData | generators and shrinking | yes |
| `Ash.Scope`, `Lagrange.Scope` | one scope per call | yes |
| `LagrangeTestKit.Seed`, `Tiers`, template database (`testing/FR-078`) | builds and clones | yes: the world uses them |
| `Gatehouse.Bookkeeping` keyed ledger, `# change:` tails | down-only rows | yes: hand lines, unchecked rules |
| Mutation task and survivor ceiling (`verification/FR-020`, `gate-on-a-mutation-survivor-ceiling`) | survivor counts per partition | yes: kits as partitions |
| `Lagrange.Verification.Runtime`, `Flow.Checks` | contract path and modes | yes: `requires` and `:refuse` added there |
| `declare-invariants-once` | resource invariants with `:refuse` and `:report` | yes: the only invariant form |
| Norm, TypeCheck (Hex) | function contracts | no: no changeset, tenant or transaction; prior art only |
| PropCheck / PropEr state machines | stateful PBT | no: StreamData and `Sequence` already cover it in Elixir without an Erlang dependency |
| Spark `examples:` and cheat sheets | DSL docs | yes |
| `boundary` (Hex) | compile-time boundaries | yes, for domains |
| ArchUnit | architecture rules | no: Java; prior art |
| A pairwise library on Hex | none maintained found | no: a 60-line greedy IPOG pass in the kit |
| `Lagrange.Loop.Locks`, `Claims`, `Schedule` | locks, claim refs, task paths | yes: extended |
| `land-every-lane-through-one-queue` | one landing queue | yes: the backstop for a missed overlap |

## Enforcement

- `testing/FR-1267`: the kits check, a gate step in the checks lane.
- `testing/FR-1268`: `mix lagrange_test_kit.inventory`, report-only until
  `inventory: :gate`; a precommit step once on.
- `testing/FR-1272`, `verification/FR-1253`: keyed, down-only ledgers of
  `Gatehouse.Bookkeeping`, written on green runs.
- `verification/FR-1240`: each kit's own suite in precommit of the package.
- `verification/FR-1241`: the mutation ceiling step, prepush.
- `verification/FR-1249` to `FR-1251`: gate steps in the checks lane.
- `verification/FR-1252`: the boundary compiler, commit gate.
- `coding-loop/FR-402`, `FR-403`: the refused start.
- The rest are kit tests that run as part of a product's suite.

## Measured method

Each stage records in `docs/agents/measurements.md`, as `MEASURED <date>`:
the suite's wall time and test count per gate (precommit, prepush), on one
machine class, median of five runs, with the base sha and the stage; the
test lines by the classifier of the ADR Grounding; and the inventory's
covered share. No target number is written before a measurement.

## Risks / Trade-offs

- **Kits become critical code.** Mitigated by mutants per law and the
  mutation row.
- **Coarse claims slow independent lanes.** Mitigated by task paths before
  app trees; measured as the watch's lock wait share.
- **Refusal in production can block work on a wrong check.** Default stays
  `:record`; refusal is per product and per contract.
- **Boundaries on an existing product** produce many opt-outs at once.
  They are listed once and fall under `verification/FR-057`.
- **Rule-line marking** is a lot of editing. The ledger starts at today's
  counts.
- **Scope of this change is large.** It lands in nine stages and a gate run; each stage
  is useful alone, and later ones may split into their own changes.

## Open Questions

As in the proposal.
