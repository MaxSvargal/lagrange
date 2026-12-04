## Why

Products keep reaching platform behaviour by copying it, because the platform has no declared place where they could add to it. Two cases this week:

- **The loop play hardcodes the host's extra apt packages.** `LagrangeHost.Playbook`'s `@loop_vars` (`packages/lagrange_host/lib/lagrange_host/playbook.ex:39`) sets `lagrange_base_extra_packages: ~w(tmux inotify-tools dbus-user-session zip)` as a play variable. A play variable beats the product's inventory, so a product that needs `qpdf` or `poppler-utils` on its loop host cannot add them. Its only ways out are to patch the platform or to keep a play of its own.
- **RESHER carries its own copies of platform tools**: approve, readonly, files, loop gates, the loop lane, tenant isolation, and more (design, "Known copies"). Each copy drifts on its own, misses every platform fix and turns a platform change into a product break nobody sees coming.

Part of the answer exists. `platform/FR-060` gives every module a tier, and the extension tier is what a product implements. `platform/FR-072` is one extension contract, and `platform/FR-074` installs an extension in one command. `platform/FR-013` makes the tenant lifecycle a point, `web-shell/FR-410` mounts the extensions' routes, and `deployment/FR-095` derives the host playbook from the extensions. The in-progress `let-extensions-extend-the-host` and `let-extensions-contribute-routes-and-setup` add more points. What is missing is the rule that sends a product to a point instead of a copy, one standard every point meets, a catalog an agent reads before it writes product code, and a lifecycle for changing a point.

Owner direction (2026-11-15, chat, translated from Russian): "We need standard platform extension points for such cases, instead of workarounds. Run the platform as a framework that products extend; part of this exists already, and it must become a rule." On the drafted best practices, the same day: "I like it, it must be applied."

## What Changes

- **The rule** (`platform/FR-264`). When a product needs behaviour the platform almost has, the fix is a platform extension point, never a product copy or patch. The product's gate reports a product module that re-implements a public or extension platform module, a product module under a platform namespace, and a product file that replaces a platform file. A known copy passes only as a dated exemption naming its follow-up, and a branch cannot add a new one. The principle goes into Principle XIII as rule 8, and rule 7 is narrowed so that it no longer reads as allowing a copy of platform code (`person/001-principle-xiii-extend-never-copy.patch`).
- **The extension point standard** (`platform/FR-265`). Every point is declared twice: in code, by `extension_point:` doc metadata on its callback or reading function, and in one spec requirement. The declaration gives the contributors (product, package or host inventory), the merge, the tier, the contract test and the version that added the point. A check refuses a point that lacks a field, cites an unknown requirement or sits on an internal module.
- **One merge order and validation at read** (`platform/FR-266`). Contributions are gathered as kernel, then registered extensions, then product, then host inventory. Lists append and are never replaced. Maps merge, and a conflict is refused naming both contributors. Each contribution is validated where it is read, and a refusal names the field.
- **A contract test per point** (`platform/FR-267`). The owning package's test kit ships a case that a product runs with its own contribution. A product contribution that no test proves is reported.
- **A catalog from code** (`platform/FR-268`). `mix gatehouse.tier --points` lists every point with its spec id, read from compiled doc metadata. The lane-protocol and orchestrator skills send an agent to it before product code bridges a platform seam.
- **Lifecycle** (`platform/FR-269`). The extension contract carries a `MAJOR.MINOR` version. A deprecated point keeps working through a shim that names its replacement and an open removal task. A break raises the major version, and its changelog entry names the affected products.
- **Migration as follow-ups.** Each known product copy and each extend-the-platform gap becomes a follow-up task naming the point it needs and the change that holds it, if any (design, "Known copies"; tasks, section 6). This change implements none of them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: the extend-not-copy rule and its gate, the extension point standard, one merge order, contract tests per point, the catalog and the contract's lifecycle; `platform/FR-013` states its tenant lifecycle point, with the product's list overriding the packages' (SCR-001).
- `deployment`: `deployment/FR-098` states its manifest `vars` point, with a later manifest overriding an earlier one's value (SCR-001).

## Impact

- `gatehouse`:
  - a copies check;
  - `Gatehouse.Tier` reads `extension_point:` metadata;
  - `mix gatehouse.tier --points`;
  - the declaration and lifecycle checks, next to `Gatehouse.Deprecations` and the `api.snapshot` check (`platform/FR-061`).
- `lagrange_resource`:
  - `Lagrange.Extension` carries the contract version;
  - `extension_point:` metadata on each callback;
  - one merge function every point's reader calls.
- `lagrange_test_kit`: a contract case per point. Packages that keep a `test_kit/` directory, such as `lagrange_engine` and `lagrange_hosting`, ship their own points' cases there.
- `lagrange_kernel` and `lagrange_host`: `mix lagrange.host.playbook` gathers the manifest points in the same order and hands them to `LagrangeHost.Playbook` as data (follow-up 6.1 for the host packages).
- `gatehouse`: `Gatehouse.Config` applies the same merges to the settings points a product fills.
- `gatehouse_openspec`: the lane-protocol and orchestrator skills name the catalog. The principles template gains Principle XIII rule 8 through the person patch.
- Products: once they take the pin, each copy listed under "Known copies" becomes an exemption row with an end date, and the follow-up that removes it.

## Non-Goals

- Implementing any follow-up. Each copy's move to its point is its own change, or a task of a change that already exists (design, "Known copies").
- Detecting every possible copy. The check catches module copies by surface and body fingerprint, namespace squatting and replaced files. A rewrite that shares neither is left to review.
- Forbidding duplication between products of code the platform does not hold. Principle XIII rule 7 still allows it.
- A second catalog file. The catalog is printed from code. No committed list sits beside it.
- Re-declaring the points that already exist. Each existing callback and manifest key gains its metadata in task 2.2 and keeps its requirement.

## Consumers

- `packages/lagrange_host/lib/lagrange_host/playbook.ex`: the loop play's `@loop_vars` replaces the host's extra packages that a product needs to add to.
- RESHER: its copies of approve, readonly, files, loop gates, the loop lane and tenant isolation, and its gaps (UI reachability, the protected-paths hook, Ash builder calls in `beam_calls`, test DB owner and app roles, `Gatehouse.Text` forbidden characters, comments, source rules, the second step of migrations).
- Axonn and Reelsberry: the hand-wired copies that `let-extensions-extend-the-host` and `let-extensions-contribute-routes-and-setup` list.

Cost: one gate check, doc metadata on the existing points, one merge function, one contract case per point, one task flag and a version constant.
Escape hatch: a product may still keep a copy as an exemption row with an owner, an end date and a follow-up, and a point's requirement may name a layer that overrides a `:single` value.
