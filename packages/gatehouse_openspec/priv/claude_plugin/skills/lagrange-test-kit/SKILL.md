---
name: lagrange-test-kit
description: The map of the Lagrange test kits for an agent that has to write a test in a product or a package - which declaration feeds which derived suite, what each suite proves, the helpers, the locks and ceilings, how to replace a hand test by a derived key, and how to run the suites focused. Use when asked to "write a test" (it holds the ladder: derived, property, example table, compact case, plain ExUnit), add or fix a "derived suite", "replace a hand test", raise or lower a ceiling, write `test/derived.lock` or `test/access.matrix`, or before writing any test against Ash resources, flows or screens on Lagrange.
---

# Lagrange test kits

A Lagrange product tests most of its behaviour without writing it: each
kit reads the declarations and derives the examples. Write a hand test
only for a behaviour no declaration states, on the ladder below. This skill is a map. Each rule
lives once, in the usage rules of the package that owns it; a product's
agent reads them as the skills `usage_rules.sync` generates. Open the file
named in a section before writing the test.

## The ladder: which test to write

Decide for each check, before you write it, and stop at the first rung that
fits. Full text with one example per rung: `lagrange_test_kit`
`usage-rules.md`, "Which test to write".

1. Derived: anything a declaration yields (`use Lagrange.Examples.Domain`,
   `use Lagrange.Examples.Matrix`, `assert_laws`, isolation) is never
   written by hand. (advisory: the reviewer judges which rung fits)
2. A declaration file and a property (`property` and `inputs/1`,
   `exercise/1` of a companion, stream_data) beat hardcoded values.
3. Where a property does not fit, an example table:
   `use Lagrange.Examples, for: {Resource, :action}` with `example` or
   `examples ... do rows end`. Inputs and expected numbers come from the
   spec or a person, never from the code. A requirement with numbers gets a
   table even when a derived suite covers the resource: a derived suite has
   no independent oracle. (advisory: where a number came from is not machine-checked)
4. Where a table does not fit, the compact case of the kit over ExUnit
   that carries tenant, actor, sandbox, fakes and clock (the checks DSL
   once `merge-the-checks-like-spec-deltas` and
   `unify-the-checks-under-one-key` land).
5. Plain ExUnit is the rare escape: the file's `# protects:` or `# guards:`
   header says why no rung above fits. (advisory: which rung fits is a judgement the reviewer reads, no step scans it)

## The kit packages

The kit packages and their rule files:

- `lagrange_test_kit`: `usage-rules.md` (cases, configuration, time,
  waits, refusals, isolation, hand lines, laws).
- `lagrange_resource`: `usage-rules/verification.md` (the derived suites
  of a product), `usage-rules/invariants.md`, `usage-rules/tenant_isolation.md`.
- `lagrange_test_kit_web`: `usage-rules.md` (journeys, routes, screens,
  surfaces, sign-in).
- `lagrange_engine`: `usage-rules.md` (flow examples, the engine kit).
- `lagrange_kernel`: `usage-rules.md` (the platform's accounts and tenancy
  generators, the generated app).

## Declarations the suites read

A suite derives from what the resource and the product module declare.
Change the declaration, not the test.

- The `verification` section of a resource (`outcomes`, `ensures`,
  `untested`): the outcome and contract properties and the written
  examples. Rules: `lagrange_resource` `usage-rules/verification.md`.
- The `invariants` section, its action laws (idempotent, undoes): the laws.
  Rules: `lagrange_resource` `usage-rules/invariants.md`.
- Ash policies, `forbid_if`, constraints, identities and `belongs_to`:
  the access matrix, the refusals and `another_tenant_reference`.
- A state machine's transitions: the sequence property and the illegal
  start states.
- `isolated?` and Ash multitenancy: tenant isolation. Rules:
  `lagrange_resource` `usage-rules/tenant_isolation.md`.
- The product module, `@behaviour Lagrange.Examples.Product`, named once in
  `config :lagrange_resource, examples_product:`: its tenants, actor kinds,
  tenant states, `references/0`, `filter_arguments/0`, `seeds/0` and
  `crosses_tenants/0`. Without one the platform's accounts serve.
  Rules: `lagrange_resource` `usage-rules/verification.md`.

## Derived suites

One line in a test file each. What each proves, and where its rule is:

- `use Lagrange.Examples.Domain, domain: D`: a base example per action,
  another tenant's actor, a missing row, each `forbid_if`, each illegal
  start state; with `derive:` the constraint, identity and read-back
  refusals, `:references` and `:without_argument`.
- `use Lagrange.Examples.Matrix, domain: D`: every action against every
  actor kind and tenant state, `Ash.can?` and a real call agreeing.
- `LagrangeTestKit.Laws.assert_laws(domains)` or `use LagrangeTestKit.Laws,
  domains: [...]`: every derived law, invariants, outcomes, sequences,
  action laws; a resource no kit covers is a skipped test with its reason.
  The resource half is `Lagrange.TestKit.Laws`.
  The rules of these three: `lagrange_resource` `usage-rules/verification.md`
  and `lagrange_test_kit` `usage-rules.md`.
- `assert_isolated(domains)` and `assert_tenant_required(domains)`: each
  read, update and destroy reaches only its own tenant's rows, and a read
  with no tenant is refused. `use Lagrange.Resource.Test.Isolation` is the
  per-resource form. Rules: `lagrange_test_kit` `usage-rules.md`,
  `lagrange_resource` `usage-rules/tenant_isolation.md`.
- `use Lagrange.Resource.Test.Transitions, resource: R`: each action a
  `RequireState` guard holds, raced by concurrent callers, has one winner.
- `use LagrangeWeb.ScreenActions, route:, control:, map:`: a screen's
  controls shown, run and refused as their actions are.
- `Lagrange.Examples.Routes`: every live route signed out, signed in, per
  actor kind, and another tenant's record.
- `use LagrangeWeb.Surface.Test, kind: kind`: every declaration a generic
  renderer draws. `LagrangeWeb.Journey`: a person's path, written by hand
  but checked against the gates it presses. Rules of the web suites:
  `lagrange_test_kit_web` `usage-rules.md`.
- Flows: `steps` examples of a flow companion and `Lagrange.Engine.Test`.
  Rules: `lagrange_engine` `usage-rules.md`.
- `mix lagrange_test_kit.inventory` lists each declaration fact with the
  law that covers it, or why none does. Rules: `lagrange_test_kit`
  `usage-rules.md`.

## Helpers

Use a helper over a hand-made one; each refuses the shortcut it replaces.

- Tenant and actor: `use Lagrange.TestKit.Scope` (the resource kit, in a
  case template) or `use LagrangeTestKit.DataCase, scope: Product` puts
  `tenant`, `actor` and `scope` into the context from `@tag actor:` and
  `@tag tenant:`; `LagrangeTestKit.Scope` is the scope value they build.
- Rows: `seed!/3` with a sample for each required attribute.
- Refusals: `LagrangeTestKit.Refusals`, `assert_forbidden/1` and
  `assert_invalid/2`; never match `{:error, _}` alone. (advisory: no source rule reads a bare error match)
- Configuration and OS variables: `with_config/2` and `with_env/1`, never
  `put_env`. (check: put_env, os_env)
- Time: `freeze/1`. Waits: `listen/1` then `assert_event/2`, or
  `LagrangeTestKit.Within`; a wait of a test's own scales with
  `LagrangeTestKit.Load`.
- A product's world: `LagrangeTestKit.World`.
- Platform generators: `Lagrange.Platform.TestSupport.Generators.Accounts`
  and `Lagrange.Platform.TestSupport.Generators.Tenancy`.
- Rules: `lagrange_test_kit` `usage-rules.md`, `lagrange_resource`
  `usage-rules/verification.md`, `lagrange_kernel` `usage-rules.md`.

## Locks and ceilings

Each file is committed and ratcheted; a run fails when it moves the wrong
way. Write them, never edit a row by hand to pass.

- `test/derived.lock`: every derived subject key. A key that vanishes
  fails until its row ends in `# change: <id>`. Rows are never deleted. (advisory: the suite reads the lock, no step reads a deleted row)
- `test/access.matrix`: the expected decision per action, actor kind and
  tenant state, and per route and kind. A row that turns from `refuse` to
  `allow` needs `# change: <id>`.
- Both are written by `MIX_ENV=test mix lagrange.examples.write`, with
  `--change <id>` for a loosened row or a retired key. Rules:
  `lagrange_resource` `usage-rules/verification.md`,
  `lagrange_test_kit_web` `usage-rules.md`.
- `hand_lines.ceiling`: the hand-written test lines per resource, checked
  by `mix lagrange_test_kit.hand_lines`. `--write` lowers rows and adds new
  ones; a row rises only with a `# change:` tail. Rules: `lagrange_test_kit`
  `usage-rules.md`.
- A suite's `test.ceiling` and an app's `smoke.ceiling` only fall.

## Replacing a hand test

A derived key replaces a hand test; the two never stand side by side.

1. Find the key that proves the same thing: the rows of `test/derived.lock`,
   the `subject:` and `derived:` tags of a derived test, or
   `mix lagrange_test_kit.inventory` for the fact.
2. No key yet: add the declaration or the `derive:` kind that derives it,
   run `mix lagrange.examples.write`, and commit the new lock rows.
3. Tag the hand test with the key it repeats; the examples formatter
   reports the key held twice. Then delete the hand test.
4. Run `mix lagrange_test_kit.hand_lines --write`: the resource's row
   falls. A behaviour no declaration states keeps its hand test.

Rules: `lagrange_test_kit` `usage-rules.md` (hand lines),
`lagrange_resource` `usage-rules/verification.md` (keys and lock).

## Running the suites focused

- One file: `mix test path/to/suite_test.exs`; one key: `mix test` with
  `--only subject:<key>`.
- A test that proves a spec scenario carries `@tag scenario: "<cap>/FR-NNN/Sn"`:
  the archive check and `LagrangeTestKit.ScenarioReport` read that one key.
  A product with another tag name sets `tests: [scenario_tags: [:its_tag]]`.
- `LAGRANGE_GATE=precommit` runs only the resources a diff touches and
  one real matrix call per action and decision; `prepush` runs every cell.
- `touched:` on a suite names the resources or paths to run under
  precommit; `resources:` limits a suite to those resources; `skip:` takes
  `{resource, action}` with a reason.
- `config :lagrange_resource, Lagrange.Examples, gate:, runs:` sets the
  default gate and the property count per gate.

Rules: `lagrange_resource` `usage-rules/verification.md`.
