## Context

See proposal.md, Why, and its table of what exists. The pieces this design builds on:

- `mix gatehouse.openspec.ash_verify` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex`) parses a contract, reads facts from the compiled DSL (`ash_verify/facts.ex`, `state/1` over `Ash.Domain.Info.resources/1`), evaluates claims (`ash_verify/claims.ex`), measures creep against the change's `.baseline.json` (`ash_verify/creep.ex`) and ranks the exit code (`verification/FR-1078`). The graded keys are a table in `ash_verify/vocabulary.ex`; `provides` is not one, so today a `provides:` key is exit 3.
- `Gatehouse.PackageSurface.Api` writes `api.snapshot` from source, per package (`platform/FR-061`). `Gatehouse.PackageSurface` classes each public function by its callers and reports `unused:` (non-blocking, `package_surface/check.ex`). `Gatehouse.SourceRules.NewExports` fails a new uncalled public function at commit (`testing/FR-306`).
- `Gatehouse.OpenSpec.DependencyMet` (`verification/FR-1293`) meets a dependency on cited anchors; its anchors are delta ids and contract `resources:` modules, and it reads without compiling.
- `infer-dependencies-from-contracts` (in lane `lane/infer-deps`) adds the adder finding (`verification/FR-1022`), shape locks (`verification/FR-1025`) and write locks (`verification/FR-1032`) from `resources:` and `writes:`. This change extends what those readers read; it does not edit that change's files and lands after it.
- The runner records a park's cause (`coding-loop/FR-442`, `hold-work-only-for-its-own-cause-and-say-so`) and queues a task after an open task of its own change (`coding-loop/FR-466`, `run-a-task-after-the-tasks-it-builds-on`).

## Goals / Non-Goals

Goals: a change can fix an interface before its code; the gate holds the code to it; consumers start on it while the implementation runs. Non-Goals: proposal.md, Non-Goals.

## Decisions

### D1. `provides:` is a contract key graded by `ash_verify`, not a new grader

The contract is already the read-only, mechanically decidable statement of a change (Principle X), and `ash_verify` already has claims, creep, a baseline and the exit ranking. `provides:` becomes a fourth graded block beside `resources:`:

```yaml
provides:
  - module: App.Ledger
    operation: added
    functions: [post/2, balance/1]
  - module: App.Ledger.Store        # a port
    operation: added
    callbacks: [insert/2]
  - module: App.Stock               # an Ash domain
    operation: modified
    code_interface:
      - {name: receive_goods, args: [document_id], operation: added}
```

Facts come from a new reader beside `Facts.state/1` that reads only provided modules (those of every open contract and of the lock): `__info__(:functions)` less compiler-generated names, filtered by `Code.fetch_docs/1` so `@doc false` and `@impl` functions are not surface; `behaviour_info(:callbacks)`; for an Ash resource `Ash.Resource.Info.interfaces/1`, for a domain the definitions of its resource references. It reads no Ash function unless the module is an Ash resource or domain, so a project without Ash grades plain modules. A module that cannot be loaded in the project where the task runs is exit 3 naming it.

*Alternatives:* (a) a separate `mix gatehouse.openspec.provides` grader: a second exit ladder and a second baseline for one contract; rejected. (b) Read from source as `api.snapshot` does: code interface definitions and DSL-generated functions are invisible in source, and the owner asked for the compiled interface; rejected. (c) Restate the Ash actions under `provides:`: `resources:` already grades actions (THE DSL WINS), so a resource's `provides:` entry holds only its code interface.

Creep is scoped to provided modules: a documented export of a provided module no entry declares. A new function elsewhere is `testing/FR-306`'s business, not the contract's.

### D2. One `interface.lock` per project, apart from `api.snapshot`

`api.snapshot` is per package, read from source, lists every public module of a package, and its rule is a changelog entry for a break. The lock is per project (a product has no `api.snapshot`), compiled, lists only provided modules, and its rule is ownership: each row names the change that declared it, and only a commit of a change that provides the module moves it. Folding the lock into `api.snapshot` would leave products without one and make every package change answer to a contract; rejected. A provided package module must be published (`verification/FR-1296/S4`), so its rows sit in both files and each keeps its own rule.

Row format, sorted, one per member:

```
fun App.Ledger.post/2 ledger-interface stub:ledger-postings
fun App.Ledger.balance/1 ledger-interface
callback App.Ledger.Store.insert/2 ledger-interface
define App.Stock.receive_goods[document_id] stock-receipts
```

The `stub:` column is written from the compiled doc metadata or action description and checked against it, so the watch and `DependencyMet` read stubs from a committed file without compiling (`verification/FR-1293`'s readers compile nothing). The lock lives at `openspec/interface.lock`, outside `openspec/specs/**`, so an implementing agent's `--write` is not a read-only edit; the check, not the path, keeps it honest. It needs no merge driver: rows are sorted and owned per module, so a textual conflict means two lanes moved one module, which the shape lock of D5 already prevents.

The commit rule reads the commit's `Change:` trailer (the task commit shape) or the lane's change. A person's commit warns rather than fails, as `verification/FR-1022` does under `GATEHOUSE_ACTOR`, so a person is never refused over a row they can explain later.

### D3. A stub is doc metadata, not a package module

`@doc stub: "ledger-postings"` is plain Elixir doc metadata, compiled into the docs chunk, needing no runtime dependency in a product or a package; an Ash action carries `description "stub: ledger-postings"`, readable through `Ash.Resource.Info.action/2`. The body is the author's choice: a fixed answer a consumer can test against, or `raise "stub: ledger-postings"`. The raise text is fixed so the runner can find it in gate output (D6). *Alternatives:* (a) a `Lagrange.Stub` exception in a low package: every product and every package below it would take a dependency for a marker; rejected. (b) Port fakes only: right for a port, and kept (`verification/FR-037`), but a plain function or an Ash code interface has no fake slot; rejected as the only form.

An interface change is an ordinary change whose contract provides members and whose tasks land them stubbed; no new `level:` or metadata key. The implementing change is named by the stubs, and `verification/FR-1022` with D4 makes it depend on the interface change because it names the module.

### D4. Provided modules join the dependency and surface readers

- `DependencyMet.anchors/3` adds each `provides:` module of the dependency; a cited provided module has landed when the lock lists every member the contract declares for it. A defined module alone is not enough here: an interface change may land a module before all its members.
- The adder finding of `verification/FR-1022` treats `provides:` `added` like `resources:` `added`; the two-adders finding applies across both keys.
- `NewExports` passes a function the lock lists; `PackageSurface.unused/2` skips a lock-listed function while an open change's artifacts name its module, and reports it again once none does, so a provided function nobody consumes still surfaces.

### D5. A provided module that changes takes a shape lock

`modified` or `removed` under `provides:` takes the exclusive shape lock of `verification/FR-1025`, keyed by module, so two lanes cannot reshape one interface at once. `added` takes none: nothing exists to collide on, and two adders are a finding (D4). The lock kind and its conflict rule are those `infer-dependencies-from-contracts` writes; this change adds a source of locks, not a kind.

### D6. A stub reach is a dependency wait on the implementing change

The runner already turns a park on an open task of the same change into a dependency wait (`coding-loop/FR-466`). A stub reach is the cross-change form: the gate output or the note names `stub: E`, the cause is `dependency` with `cause_ref: change:E`, and the watch re-queues the task when the lock holds no `stub:E` on the base or E is archived. The task waits, not the change: its other tasks run, since by `coding-loop/FR-465` only tasks after it in the default chain queue behind it. A task of E reaching its own stub is E's failure, since replacing that stub is its work.

### D7. Candidates 3 and 4 stay with the changes that own them

Boundaries: package tiers and Boundary exports (`platform/FR-060`, `declare-the-public-surface-in-one-place`) and product domain boundaries (`verification/FR-1252`) already refuse a call outside a declared export at compile time. A provided module must be published (D2), which is the only link this change needs. Scheduling: `coding-loop/FR-492` orders by the work waiting on a change; an interface change has every consumer waiting on it, so it starts first under that rule without a critical-path order, which `wait-less-on-dependency-chains` D5 considered and rejected.

## Enforcement

- `ash_verify` exit codes for `provides:` and stubs (`verification/FR-1296`, `verification/FR-1298`), run by the loop as the convergence oracle and by `mix gatehouse.openspec.check`.
- A new gate step `interface` (`mix gatehouse.openspec.interface`) in precommit and prepush in `ops/lib/gates.ex` and in the product gate preset; it fails on a lock that disagrees with the code and, under `GATEHOUSE_ACTOR=agent`, on a row its change does not provide (`verification/FR-1297`).
- The status check for a stub naming a closed change and for adders (`verification/FR-1298/S3`, `verification/FR-1299/S1`).
- The runner's park cause and the watch's re-queue (`coding-loop/FR-502`).

## Reuse record

- `Gatehouse.OpenSpec.AshVerify` with `Vocabulary`, `Claims`, `Facts`, `Creep`, `Output`: extended with `provides`; adopted, not forked (D1).
- `Gatehouse.PackageSurface.Api` and `api.snapshot`: considered as the digest and kept apart (D2); its row spelling (`fun`, `callback`) is reused in the lock.
- `Gatehouse.PackageSurface` (`unused/2`) and `Gatehouse.SourceRules.NewExports`: exempt lock rows (D4).
- `Gatehouse.Graph.References` tiers: read for `verification/FR-1296/S4`.
- `Gatehouse.OpenSpec.DependencyMet` and `Gatehouse.OpenSpec.Contract`: anchors (D4).
- The adder finding and `mix gatehouse.openspec.locks` of `infer-dependencies-from-contracts`: extended once it lands (D4, D5).
- `Lagrange.Ports.Conformance` and port fakes (`verification/FR-037`): kept as the stub form for ports (D3).
- `Lagrange.Loop` runner park causes (`coding-loop/FR-442`, `coding-loop/FR-466`) and the watch's queue: extended (D6).
- `Gatehouse.Bookkeeping` merge drivers: not needed, the lock is sorted and module-exclusive (D2).

## Risks / Trade-offs

- [A consumer tests against a raising stub and learns nothing until the implementation lands] -> D6 turns that into a wait on the one task, not a failing stream; an author who wants consumers to progress writes a fixed-answer stub or a port fake.
- [An interface fixed too early is wrong] -> the providing change, or a new change providing the module as `modified`, moves it; the cost is one contract line and a shape lock, which is the point.
- [Generated functions leak into creep] -> creep reads documented exports only and skips `__*__` names; an Ash resource entry grades only `code_interface:`.
- [The lock grows stale when a provided module is deleted outside a contract] -> `verification/FR-1297/S2` fails the gate on the next run, naming the declaring change.

## Evidence

- Contracts with no `resources:` module: `for d in openspec/changes/*/; do ...; done` over the 276 open contracts at `ef599b218`, a contract counted when it has no `- module:` line under `resources:`: 268 (MEASURED 2026-11-16).
- Package API rows: 3,390 `fun` rows across `packages/*/api.snapshot` at `ef599b218` (MEASURED 2026-11-16); no product checkout holds an `api.snapshot`.
- `package_surface` `unused:` is non-blocking (`package_surface/check.ex`, `blocking?/0` is false); `new_exports` is blocking at commit (`testing/FR-306`).

## Open Questions

- Whether RESHER's roadmap should write its domain changes interface-first by default. A person decides it per roadmap; nothing in this change requires it.
