## Context

The platform already has extension points, but they live in different places and each one follows its own rules:

- callbacks of `Lagrange.Extension` (`platform/FR-072`, and the optional callbacks of `let-extensions-contribute-routes-and-setup`);
- the roles manifest keys `LagrangeHost.Playbook` reads (`deployment/FR-095`, `FR-247`, and `FR-277` to `FR-280` in `let-extensions-extend-the-host`);
- the tenant lifecycle participants (`platform/FR-013`);
- `.gatehouse.exs` settings that a product fills, such as `source_rules:`, `readonly_allow:` and `readonly_deny:`.

None of them says who may contribute, in which order, or how a product proves its contribution. Nothing lists them all. So an agent in a product that does not find a point copies the platform module, and the gate sees nothing wrong.

The loop play shows the cost of an undeclared merge. `@loop_vars` in `LagrangeHost.Playbook` is written into the play's `vars:`. In Ansible, play vars take precedence over inventory group vars, so the product's `lagrange_base_extra_packages` is silently ignored on a loop host.

## Decisions

- **D1. The rule goes into Principle XIII as rule 8, not into a new principle.** XIII already governs what moves into packages and how a product drops below a primitive (rule 4, escape hatch). A copy of platform code is the failure that rule 4 exists to prevent. Rule 7 allows duplication between products, and it is narrowed to code the platform does not hold, so the two rules cannot be read against each other. The text is in the person patch, because the principles file is read-only to an agent (Amendment record below).
- **D2. A point is declared by doc metadata on the code that reads it.** `@doc extension_point: [...]` on a callback or on the function that reads a settings or manifest key. `Code.fetch_docs/1` reads it from the compiled beam, as `Gatehouse.Graph.References.moduledocs/1` already reads the tier. So the catalog cannot drift from the code, and no list is kept by hand. Rejected: a registry module listing the points, because it would be a second place (`declare-the-public-surface-in-one-place` removed three such places for tiers). Rejected: a committed generated catalog file, because agents can run the task and a file would need its own drift check.
- **D3. Copy detection uses three cheap signals, and the ledger catches the rest.** (a) Surface: a product module holds at least three public functions and at least half of a platform module's public name/arity pairs. (b) Body fingerprint: the AST of each function, with variables renamed by position, aliases expanded and metadata dropped, is hashed, and half of the platform module's hashes appear in one product module. (c) Namespace: a product defines a module under a prefix a dependency's application owns. A replaced file is a product file whose path, relative to a platform package's `priv/`, matches a file there with the same content hash or the same first heading. A module that calls the platform module, by `Callers.read/1`'s call graph, is excluded from (a) and (b). Rejected: a general clone detector, because the three signals catch every known copy in the RESHER audit at a fraction of the cost.
- **D4. Known copies are exemptions with an end date, and only the base may hold one.** A row names the copy, the platform module, a reason, an owner, an end date and the follow-up. It is read through the ledger of `verification/FR-1282` once `rebuild-the-gates-on-one-check-kernel` lands, and until then through a keyed `Gatehouse.Bookkeeping` file with `ratchet: :down`. A row the base does not hold fails (`platform/FR-264/S5`), so an agent cannot exempt the copy it is writing. The person adds the first rows when a product takes the pin.
- **D5. One merge function, four layers.** `Lagrange.Extension.Points.gather/3` takes the point's declaration and the contributions in layer order, and returns the merged value or a refusal. It lives in `lagrange_resource`, beside `Lagrange.Extension`, and the kernel's extension readers call it. `lagrange_host` depends on no Lagrange package, so the kernel's `mix lagrange.host.playbook` gathers the manifest points and hands the result to `LagrangeHost.Playbook` as data, the way it already hands over the name table. `gatehouse` runs in products without Lagrange packages, so `Gatehouse.Config` applies the same three merges to its settings points itself. One property suite runs against both, so the two cannot disagree (Open Questions). The host inventory layer for a playbook point is gathered by the derivation, not by Ansible precedence. Each layer is written as its own variable (`<point>_kernel`, `_extensions`, `_product`, `_host`), and the role concatenates them. No layer's value can replace another's.
- **D6. Duplicates in an append list keep their first place.** The host packages case shows why: two layers that both need `zip` must not install it twice, and a later layer must not move it. Order matters for routes, plugs and roles, so the first place wins.
- **D7. The catalog is a flag of `mix gatehouse.tier`.** That task already reads every package's tiers and prints the public and extension surface (`--surface`, `platform/FR-088`). Points are a view of the same modules. Rejected: a new `mix lagrange.extensions`, because the kernel cannot see `gatehouse`'s own settings points, and `unify-the-platform-command-line` asks for one command per job.
- **D8. One contract version for the whole contract.** The version is a constant in `Lagrange.Extension`, and each point records the `since:` version that added it. Per-package versions already exist in changelogs (`platform/FR-061`). The contract version answers "can my product's contributions still work" across all packages at once. `Affects:` is checked for presence, not for truth: the platform cannot see its products, and the proposal's `## Consumers` already names them (`verification/FR-058`).

## Reuse record

- `Gatehouse.Graph.References.moduledocs/1` and `tiers/1`: the beam metadata reader. D2 adds the `extension_point:` key.
- `Gatehouse.Tier.surface_report/1`: the per-package listing that `--points` extends.
- `Gatehouse.PackageSurface` `Callers.read/1` (with the builder calls of `count-ash-builder-calls-in-the-package-surface`): the call graph that excludes callers from the copies check.
- `Gatehouse.Deprecations` (`testing/FR-300`): the removal date of a shim. `platform/FR-269` adds the removal task.
- `Gatehouse.Bookkeeping` keyed rows and the FR-1282 ledger: the exemption rows.
- `mix gatehouse.openspec.approve` and the obligations lock: resolving an `id` against the living specs and open changes.
- `Lagrange.Extension` and `platform/FR-072`'s registration order: the order of the second layer.
- Considered and rejected: `Gatehouse.Registries`, which lists named things but has no merge or contract; Boundary, whose `exports:` says what is nameable and not what is contributable; ExUnit case templates alone, which give no merge or validation.

## Enforcement

- The copies check (`platform/FR-264`) runs in the product's precommit through the step that already reads tiers.
- The declaration and lifecycle checks (`platform/FR-265`, `FR-267`, `FR-269`) run in the platform's `surface` step and in each product's gate.
- `mix gatehouse.openspec.check` holds each scenario to its test.
- The skills' text (`platform/FR-268/S3`) is held by a test that reads the shipped skill files.
- The principle is review-enforced until the copies check lands. The patch says so, by the Mechanism Rule.

## Known copies

From the RESHER audit made earlier in the orchestrator session, summarized here by name only. RESHER's code was not read for this change.

| Copy or gap | Platform point it needs | Change that holds it |
|---|---|---|
| RESHER approve | `mix gatehouse.openspec.approve` | `let-a-product-approve-through-the-platform-task` (approved), RESHER 151 task 2.1 |
| RESHER readonly | `readonly:`, `readonly_allow:`, `readonly_deny:` and the write guard | `guard-an-agents-writes-from-the-readonly-setting` (approved) |
| RESHER files | the gate run's file index (`verification/FR-1285`) | `rebuild-the-gates-on-one-check-kernel` (approved) |
| RESHER loop_gates | the one gate ladder | `give-every-repository-one-gate-ladder-and-lane-worker` |
| RESHER loop_lane | the lane worker and `mix gatehouse.lane.new` | `give-every-repository-one-gate-ladder-and-lane-worker` |
| RESHER tenant_isolation | the test kit's tenant isolation case | `make-the-test-kits-catch-a-products-faults`, `generate-scoped-resources-with-tenant-isolation` |
| ui_reachability | a product check in a pack (`verification/FR-1286`) | none, follow-up 6.3 |
| protected-paths hook | `mix gatehouse.openspec.protected_paths` and the write guard | `guard-an-agents-writes-from-the-readonly-setting` |
| beam_calls Ash builders | `Callers.read/1` builder calls | `count-ash-builder-calls-in-the-package-surface` (approved) |
| test DB owner and app roles | the test template's role config | `fit-the-test-kits-to-a-products-roles-and-members` (approved) |
| `Gatehouse.Text` forbid_chars | a `:append` settings point for forbidden characters | none, follow-up 6.4 |
| comments | a `:append` point for comment rules | none, follow-up 6.5 |
| SourceRules rules | product packs | `rebuild-the-gates-on-one-check-kernel` (`verification/FR-1286`) |
| migrations second step | a point in `mix lagrange.migrations.check` for a product's second step | none, follow-up 6.6 |
| loop host extra apt packages | an `:append` playbook point | none, follow-up 6.1 |

## Amendment record

- **Principle affected:** XIII, rules 7 and 8 (`person/001-principle-xiii-extend-never-copy.patch`).
- **What disqualified the prior text:** rule 7 permits duplication without saying "between products". An agent reads it as permission to copy a platform module into a product. RESHER holds six such copies, and the loop host's packages could only be added by a patch.
- **Rationale:** a copy loses every platform fix and hides the missing extension point. The platform is its own first consumer of the behaviour, so a product that needs it is the second consumer that rule 1 waits for.
- **Migration impact:** no spec or change is invalidated. Existing copies become dated exemptions (D4) with the follow-ups above.
- **Version:** MINOR, since a rule is added and rule 7 is narrowed without removing what it allowed between products.
- **Trade:** a product that needs a small change now waits for a platform point instead of patching locally. The exemption row is the bounded way to ship meanwhile.

## Risks / Trade-offs

- **False positives on small modules.** The surface signal needs at least three public functions, and a finding can be exempted with an end date. The fingerprint threshold is a number a test fixes, and it is tuned on the audit's copies.
- **Points multiply.** Every point costs a requirement, metadata and a contract case, which is the price of a promise. Principle XIII rule 2 still keeps a point that only one product asks for out of the package. The point is added when a second consumer, the platform itself included, needs the behaviour.
- **Ansible precedence for host points.** Splitting a point into four layer variables changes role templates. The follow-up keeps the old variable as a deprecated alias (`platform/FR-269`).

## Open Questions

- Should `gatehouse` keep its own copy of the three merges for settings points, or depend on a tiny shared package? Pick: keep it in `Gatehouse.Config` with the shared property suite. Gatehouse must run in a repository with no Lagrange package, and a new package for a single function breaks Principle XIII rule 2.
- Should the copies check block from the day it lands, or warn for one release while products add their exemption rows? Pick: block, with the person adding RESHER's rows in the same pin bump. A warning nobody reads leaves the copies in place.
