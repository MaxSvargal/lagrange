## Why

This change is the first stage under the Lagrange ADR "Derive verification from declarations" (lane `derived-verification`). It adds no capability of its own and takes its requirement ids only in `verification` and `testing`.

A product on Lagrange still writes most of its tests by hand, and the platform's derived suites do not reach it. RESHER (counted 2026-11-14 on its tree `cd334711`, design.md Context) holds 81 524 test lines and 7 131 support lines, and none of its files uses a platform test kit. After its planned moves onto the platform, about 72 000 to 74 000 lines remain. Of the test bodies left, 14 296 lines check what a declaration already says: who may run an action (3 575 lines in the domain, 626 on screens), another company's rows (2 119 and 661), refused input (5 172 and 1 534) and properties (609). Each is written again per resource, with its own helpers: 2 026 helper functions in 872 distinct names.

The derivations exist, but in a place and shape a product cannot use. `Lagrange.Examples.Domain` (`verification/FR-059`) already builds a base example for every action and derives another tenant's actor, a missing row, each `forbid_if` and each illegal start state from it (`verification/FR-013`, `FR-014`), and a sequence property over the transitions (`verification/FR-018`). It lives in `lagrange_engine`'s test kit and compiles only when the platform's own accounts generators are loaded, so its actor is always the platform's member of the platform's tenant. It derives nothing per role, nothing per tenant state, nothing from a constraint, and nothing for a product's own screen. When a declaration is removed, the derived test goes with it, and nothing fails.

## What Changes

- **The derived examples reach a product.** The resource half of the examples kit (base, derived access and transition examples, outcome and sequence properties) ships with `lagrange_resource`. It is compiled in test only and does not need `lagrange_engine`. Its tenant, its actors and its tenant states come from one product module with three callbacks. The platform's accounts stay the default (`verification/FR-1233`).
- **One access matrix per product, derived and pinned.** Every action is run against every actor kind and tenant state the product module names. Each cell checks `Ash.can?` and a real call, and fails when the two disagree. The expected decisions sit in a committed matrix file. A cell that differs from its row fails. A row turns from refuse to allow only with a `# change:` tail. A written example overrides one cell, so only the exceptions are written by hand (`verification/FR-1234`).
- **Refusals derived from constraints.** Each attribute or argument constraint an action accepts gets an example that breaks it: `allow_nil? false`, length, `match`, `one_of`, min and max. The example expects the action's invalid error on that field, with the constraint's message in each locale the product ships, and no row written. Each identity gets a duplicate example, and each create and update gets a read-back example that compares the stored values with the inputs (`verification/FR-1235`).
- **A derived test cannot vanish silently.** Each run writes the derived subject keys it holds to a lock file. A key that disappears, because a constraint, policy or transition was removed, fails until its row leaves the lock in a commit that names a change (`verification/FR-1236`).
- **A product's own screen is checked against its actions.** A suite over a LiveView maps each control that names an action to that resource action. It checks four things: the control is shown exactly when `Ash.can?` allows it; pressing it runs that action; the event a refused actor forges is refused, changes nothing, and shows a refusal text; and a disabled control states why (`verification/FR-1237`).
- **Every declared state is reachable.** The sequence property over a resource's transitions (`verification/FR-018`) also fails when a declared state is never reached from the initial ones, or when a transition the machine does not declare succeeds (`verification/FR-1238`).
- **Derived suites stay inside the gate's budget.** One base state per tier is built once and shared read-only. `Ash.can?` checks every matrix cell, but `mix precommit` makes a real call only for one cell per action and decision. `mix prepush` makes a real call for every cell. Property runs follow the per-gate count of `verification/FR-019`, and precommit runs only the suites of the resources a diff touches (`verification/FR-1239`).
- **Refusal assertions in one place.** The kit gets two helpers. `assert_forbidden/1` checks an action's forbidden error. `assert_invalid/2` checks an invalid error by field, and by message text in a locale. Both read Ash errors and the refusal a screen shows (`testing/FR-1262`).
- **Laws over every domain.** One call runs every derived property in a product's domains: the invariants of `testing/FR-1050`, the outcome properties of `verification/FR-016`, and the sequence properties of `verification/FR-018` and `FR-1238`. It fails when a resource that declares an invariant, outcomes or a state machine gets no property (`testing/FR-1264`).
- **Action laws are declared, not written.** In the `invariants` section, a resource can declare that one action is idempotent, or that one action undoes another for a measure the resource names. The laws call derives one property for each (`testing/FR-1265`).
- **Hand-written test lines per resource are ratcheted.** A task counts the hand-written test lines that name each resource. It writes one row per resource to a keyed `hand_lines.ceiling` under Bookkeeping `ratchet: :down`. A row rises only with a `# change:` tail, so derived tests replace hand-written ones instead of joining them (`testing/FR-1263`).
- **A test states its tenant and actor once.** A case template builds the tenant and the actor through the product module and puts them, with an `Ash.Scope`, in the test context. Builders use it when they get no tenant. The action under test still names its scope, so an unscoped call keeps its own refusal (`testing/FR-1266`).

## Non-Goals

- New verification declarations for access. The matrix reads the Ash policies and the product's actor kinds as they are. A product's own access section, such as RESHER's 154, stays the product's.
- An invariant language. The `invariants` section and its enforcement are `declare-invariants-once`, and this change adds only the two action laws and the sweep. A law across two resources is still a product `scan`.
- A screen DSL. `LagrangeWeb.Screen` and its `:screen` surface kind are being removed (`remove-the-record-screen`). The screen suite reads the controls a hand-written LiveView renders.
- Moving flow examples. Examples with `steps` (`verification/FR-035`) stay in `lagrange_engine`.
- A failing gate on lines per declaration (`ratchet-product-lines-per-declaration` reports them only). The per-resource ceiling here fails a commit, like every keyed ceiling.
- Deleting a product's tests. A product deletes a hand-written test only beside a derived key (`verification/FR-033`), through its own coverage map.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1233` to `FR-1239`.
- `testing`: adds `testing/FR-1262` to `FR-1266`.

## Impact

- `lagrange_resource`: a `test_kit/` with the resource half of `Lagrange.Examples` (the companion macro, base, derive, given, runner, properties, sequence, the domain suite) moved from `lagrange_engine/test_kit`; the product module and flow engine behaviours; the matrix, the refusals and the derived-key lock; `Lagrange.TestKit.Laws` and `Lagrange.TestKit.Scope`; `mix lagrange.examples.write`; two action laws in the `invariants` section.
- `lagrange_engine`: its test kit keeps `steps`, flow subjects and the companion tooling, and implements `Lagrange.Examples.Flows`; module names and `use` lines stay.
- `lagrange_kernel`: the platform default product module in its test kit, named in its test application env.
- `lagrange_test_kit`: `assert_forbidden/1` and `assert_invalid/2` (`LagrangeTestKit.Refusals`), `mix lagrange_test_kit.hand_lines`, surface list, README and usage rules.
- `lagrange_test_kit_web`: `LagrangeWeb.ScreenActions`, which signs in through a `sign_in:` function, by default `Lagrange.TestKit.SignIn` (`fit-the-test-kits-to-a-products-roles-and-members`).
- `gatehouse`: `**/hand_lines.ceiling` (keyed), `**/access.matrix` (lock) and `**/derived.lock` (register) in the default bookkeeping kinds, the first two ratcheted down, and `refuse` to `allow` read as a raise; no new step.
- Products: nothing changes until a product names its module and uses a suite. A matrix or lock file appears on the first `--write`.

## Consumers

- RESHER: `test/resher/accounts/rights_elevation_test.exs`, `test/resher/accounts/isolation_test.exs` and `test/resher_web/accounts/user_groups_live_test.exs` check, by hand, what the matrix and screen suites derive. RESHER change `190-derive-tests-from-declarations` adopts every item and pins the ceiling.
- Lagrange: `packages/lagrange_kernel` runs the matrix and the laws over its accounts and tenancy domains. Its own hand-written policy tests are the first ones moved behind derived keys.

Cost: one moved kit half, one behaviour of three callbacks, three derived kinds, two helpers, one screen suite, one count task and one bookkeeping kind.
Escape hatch: a written example overrides any derived one. `skip:` takes `{resource, action}` with a reason. Without a product module and a suite, nothing runs.
