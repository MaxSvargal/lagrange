## Why

The owner asked on 2026-11-16 for agents to work in parallel safely by fixing a domain's or package's public interface first and checking it automatically. Today a change can only state structure for Ash resources: a contract's `resources:` names modules, actions and attributes, and `mix gatehouse.openspec.ash_verify` grades them. A plain module, a port's callbacks and an Ash code interface have no contract key, so:

- 268 of 276 open Lagrange contracts name no `resources:` module (MEASURED 2026-11-16 at `ef599b218`, design.md, Evidence). For them `verification/FR-1022` (`infer-dependencies-from-contracts`) finds no adder and `verification/FR-1293` (`wait-less-on-dependency-chains`) no module anchor, so a consumer waits on the whole change that adds what it calls, or starts before it exists.
- Nothing ties a change of a published function to a change's contract. `api.snapshot` (`platform/FR-061`) holds a package's public rows, and `mix gatehouse.api --write` rewrites it for whichever commit edits the source. A lane can change the shape a parallel lane builds on, and only the second lane's compile finds out. A product has no committed interface at all.
- A consumer change cannot start on an interface alone. It waits until the change that adds the code has landed it whole, since there is no agreed form for "declared, not yet built".

## What exists, and what this change adds

| Candidate | What already covers it | Verdict |
|---|---|---|
| (1) `provides:` in a contract, graded against the compiled interface and a committed digest | `ash_verify` grades `resources:` actions and attributes with creep (`verification/FR-1078`), but not code interfaces, plain modules or callbacks. `api.snapshot` digests a package's public rows from source, per package, not per change, and no product has one. `package_surface` reports `unused:` public functions; `new_exports` (`testing/FR-306`) a new uncalled export. | **Added**: `provides:` (`verification/FR-1296`) and an interface lock that only a contract may move (`verification/FR-1297`). |
| (2) An interface-only change lands first with stubs; consumers depend on it alone | `verification/FR-1293` already meets a dependency once a cited module is defined; port fakes and conformance suites (`verification/FR-037`) give a stub form for ports only. Nothing marks a stub, grades the change that must replace it, or stops a consumer's turn that reaches one. | **Added**: the stub marker and its grading (`verification/FR-1298`), provided modules as anchors, adders and locks (`verification/FR-1299`), and a stub reach as a dependency wait (`coding-loop/FR-502`). |
| (3) Cross-package or cross-domain calls only through declared interfaces | Packages: moduledoc tiers, Boundary exports and `layers` (`platform/FR-060`, `declare-the-public-surface-in-one-place`). Product domains: `verification/FR-1252` (`derive-verification-from-declarations`) makes each Ash domain a boundary. | **Covered.** This change adds one link only: a provided package module must be published (`verification/FR-1296/S4`). |
| (4) The watch schedules by critical path | `coding-loop/FR-492` (`wait-less-on-dependency-chains`) orders startable changes by the work waiting on them, and its design D5 rejected chain length as the key. | **Not added.** An interface change shortens chains by itself: consumers wait on it, not on the implementation. |

## What Changes

- **A contract may declare `provides:`** (`verification/FR-1296`). Each entry names a module and the operation, and lists its functions as `name/arity`, its callbacks, or, for an Ash resource or domain, its code interface definitions by name and `args`. `ash_verify` reads the compiled module: a declared entry missing is remaining work (exit 1), an undeclared public export of a provided module is creep (exit 2), and a malformed entry or an unpublished package module cannot be graded (exit 3).
- **An interface lock** (`verification/FR-1297`). `openspec/interface.lock` holds one row per provided function, callback or definition, with the change that declared it. `mix gatehouse.openspec.interface` fails when a listed module's compiled interface differs from its rows. A commit that adds, changes or drops a row its change's contract does not provide fails for an agent and warns for a person.
- **Stubs** (`verification/FR-1298`). A provided function may land with the doc metadata `stub: E`, and an Ash action with the description `stub: E`, where E is the open change that builds it. The interface change grades as built; E grades as remaining work while a stub names it, and as creep when it moves a lock row it does not provide.
- **A provided module orders and locks work** (`verification/FR-1299`). An added provided module is an adder for `verification/FR-1022` and an anchor for `verification/FR-1293`, landed once the lock lists every row the contract declares; a modified or removed one takes a shape lock on that module (`verification/FR-1025`).
- **A stub reach is a dependency wait** (`coding-loop/FR-502`). A consumer task whose turn reaches `stub: E` waits on E without an ask, a park against the stream or a hold, and is queued again when no stub names E on the base.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1296` to `verification/FR-1299`.
- `coding-loop`: adds `coding-loop/FR-502`.

## Impact

- `gatehouse_openspec`: the `ash_verify` vocabulary, claims, facts and creep (`provides` and stubs); `mix gatehouse.openspec.interface`; anchors in `Gatehouse.OpenSpec.DependencyMet`; adders and locks beside the code `infer-dependencies-from-contracts` writes.
- `lagrange_loop`: the runner's park cause for a stub reach and the watch's re-queue.
- `ops/lib/gates.ex`: one `interface` step in precommit and prepush; the product gate preset gets it too.
- The `lagrange` schema's contract template documents `provides:`.
- No package `lib` module is added for stubs: the marker is doc metadata and an action description.

## Non-Goals

- Typespecs. Names, arities and code interface `args` are graded; spec equality is not.
- Requiring `provides:`. A change that declares none behaves as today, and a module no contract has provided is not in the lock.
- A boundary check of its own, or a scheduling order of its own (candidates 3 and 4 above).
- Generating stubs or consumer fakes. An agent writes them; a port keeps its fake and conformance suite (`verification/FR-037`).
- Replacing `api.snapshot`. It stays the package's breaking-change record (design.md, D2).

## Metric

- Open contracts that add a module another open change names but declare it nowhere a reader can see: 268 of 276 contracts have no module at all on 2026-11-16; target 0 findings of `verification/FR-1299/S1`'s kind on the first status run after task 4.1, falsified by a status run that reports one.
- Falsifiable acceptance: in the fixture of `coding-loop/FR-502/S1`, two consumers start on the tick after the interface change lands, while the implementing change is still open. A fixture where either waits for the implementing change fails it.
