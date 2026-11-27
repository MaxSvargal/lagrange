## Context

A product's agent reads the kit through the skills `usage_rules.sync`
generates from each dependency's usage rules, and, in a Lagrange lane, through
the gatehouse plugin's skills. The kit grew in four approved changes
(`derive-verification-from-declarations`, `prove-a-products-scenario-by-a-platform-test`,
`ratchet-product-lines-per-declaration`, `approve-a-products-contract-tests-and-amendments`)
and one draft (`derive-a-products-tests-from-its-declarations`). They sit
together on `lane/kitmerge-1126`, not yet on main. Each wrote its own rule
lines; nobody wrote the map an agent needs to choose between them.

## Evidence

Inventory of 2026-11-26 over `lane/kitmerge-1126` (5d7175443 and its merges of
main, `lane/kittails-1125` and `lane/kitlock-1125`), topic by topic. "UR" is
a package's usage rules.

| Topic | Where an agent finds it today | Gap |
|---|---|---|
| Declarations the suites read: the `verification` DSL, `invariants`, `isolated?`, `RequireState`, the product module | resource UR `usage-rules/verification.md`, resource `usage-rules.md` DSL reference, `docs/agents/testing-fixtures.md` | Nothing says which declaration feeds which suite; the product module's callbacks are in no doc |
| Derived suites: `Lagrange.Examples.Domain`, `Matrix`, `Routes`, `Flows`, `LagrangeWeb.Journey`, `Surface.Test`, `ScreenActions`, `LagrangeTestKit.Laws`, `assert_isolated`, `assert_tenant_required`, `Resource.Test.Transitions`, the engine and kernel kits | spread over five UR files and `docs/agents/testing*.md` | No list of the suites with what each proves; `Flows`, the resource half of `Laws`, `Kit.check/1` and `mix lagrange_test_kit.inventory` are in no UR |
| Helpers: `Scope` (both), `Refusals`, `seed!/3`, `World`, `Within`, `Load`, `with_config`, `with_env`, `freeze` | test kit UR, `verification.md` | `LagrangeTestKit.Scope` and `use DataCase, scope:` are in no UR; the two `Scope` modules are not told apart |
| Locks and ceilings: `test/derived.lock`, `test/access.matrix`, `hand_lines.ceiling`, `test.ceiling`, `mix lagrange.examples.write`, the gate profile | `verification.md`, test kit UR, `docs/agents/testing-tiers.md` | Row formats, `# change:` tails, `LAGRANGE_EXAMPLES_WRITE`, `runs:` and the relation of `hand_lines.ceiling` to the others are in no UR |
| Replace a hand test by a derived key | `docs/agents/testing.md` (overlap registry) | No doc links it to `hand_lines` falling or says how to find a derived key (`derived.lock` rows, `subject:` and `derived:` tags) |
| Run the suites focused | `docs/agents/testing.md` (`mix test FILE`) | `LAGRANGE_GATE=precommit`, `touched:` and `resources:` as ways to narrow a run are named only in passing |
| Plugin skills | lane protocol, orchestrator, reviewer | No test kit skill; none points at the kit |

Contradictions found, each a task below or a gap of the sibling draft:

1. Test kit UR line 3: "only `surface/0` entries are public"; the code
   classes by module tier, and the same file recommends tier-public modules.
2. `tenant_isolation.md:150` to `157`: the isolation kit "is compiled from
   `test/support`" and "not part of the published package"; it is in
   `test_kit/` and in `files:`.
3. `verification.md` tells a product to `use` `Lagrange.Examples.Domain`,
   `Matrix` and the gate, whose moduledocs are `tier: :internal`, so neither
   the snapshot nor `package_surface` treats them as a product's surface.
4. Test kit UR: `hand_lines --write` "only lowers rows"; the task's moduledoc
   says it lowers rows and adds new ones, and a row rises with a `# change:`
   tail.
5. `docs/agents/testing-pipelines.md` lists a fixed set of actor kinds; the
   kit takes the product's `actor_kinds/0`.

Count of public functions no usage-rules file names, by a script over the 60
usage-rules files on that tip with the matching rule of `testing/FR-1567`:
test kit surface modules 45 (`Database` 15, `Owner` 11, `Shares` 9, the rest
small); kit snapshots about 155, of which `Lagrange.TestKit.GeneratedApp` 28,
`Lagrange.Engine.Test` 24, `Lagrange.Engine.Port.Fake` 15. Matched first:
`mix gatehouse.openspec.related "test kit usage rules skill agent docs derived suites"`
named `verification/FR-055`, `count-an-assertion-moved-into-a-test-kit`,
`name-seed-3-in-the-test-kit-scenarios` and `read-the-kit-hygiene-rows-from-lagrange-gen`;
none proposes a skill or a naming check. `name-the-scenarios-each-kit-entry-proves`
(draft) adds a `Proves` column to the README table and is compatible.

## Decisions

### D1 One skill that routes, rules stay where they are

The skill is a map: for each topic it names the suite or helper, what it
proves in one line, and the usage-rules file that holds the rule. A rule's
text stays in one usage-rules file, so `usage_rules.sync` keeps a product's
generated skills current and `verification/FR-055` keeps guarding them. The
skill is checked by the plugin's existing skill checks (name, phrases, length,
English, no repository path) plus one: every module it names exists.

### D2 The naming check reads the snapshots

`mix gatehouse.api --write` already writes each kit's public functions into
`test_kit.snapshot` and `api.snapshot`; the rule reads those, not the
compiled modules, so it runs in `source_rules` without a build. A function
counts as named in its own package's usage rules only: a kit's rules are
what `usage_rules.sync` hands the product.

### D3 Fix the text, do not widen the surface

Contradiction 1 is fixed in the rule's text: it names `surface/0` and the
`tier: :public` modules as the kit's surface, which is what
`package_surface` checks. Contradiction 3 is a question (below), not a text
fix.

### D4 The sibling draft's gaps stay its own

The gaps listed in proposal.md under Non-Goals belong to task 7.1 of
`derive-a-products-tests-from-its-declarations`. This change's tasks run
after it and the rule of `testing/FR-1567` then holds that task to them.

## Risks / Trade-offs

- The rule turns red on main for about 200 functions at once. Tasks 3.1 to
  3.4 name them in the same lane commit as the rule of 2.1; a `kit_usage_rules` row in
  `source_rules` exemptions is not added.
- A rule line that names a function only to satisfy the check is noise.
  Grouping by module (one line naming `Owner`'s functions) keeps it short.

## Open Questions

- Contradiction 3: should `Lagrange.Examples.Domain`, `Matrix` and `Gate` be
  `tier: :public`, since a product `use`s them? Options: (a) mark them public
  in `derive-a-products-tests-from-its-declarations` and let the snapshot and
  `package_surface` carry them (recommended: the rules already tell products
  to use them); (b) keep them internal and route products through a public
  facade, which does not exist yet.
