## Context

See proposal.md, Why. Facts read on `origin/main` `0d7a4bad5`:

- `Lagrange.Examples.Domain` (`packages/lagrange_engine/test_kit/lagrange/test_kit/examples/domain.ex`) derives a companion for every action of a domain that no written companion covers. It holds the base of `verification/FR-059` and the examples `Lagrange.Examples.Derive` builds: another tenant, a missing row, each `forbid_if`, and each illegal start state from both the `verification` section's `transition` and `AshStateMachine` transitions (`derive.ex:180-200`).
- `Lagrange.Examples.Generated` and `Lagrange.Examples.Given` compile only when `Lagrange.Platform.TestSupport.Generators.Accounts` is loaded. The actor is always `:member` of a tenant built by `Generators.Tenancy`. `refused?/2` skips an action a member is refused, so a role that only admins hold is never derived.
- Only `runner.ex`, `step.ex`, `steps.ex`, `properties.ex` (through `Flow.Checks`) and `domain.ex` (through `Engine.Test.Glue`) reference `Lagrange.Engine`. Base, derive, given, generator, sequence and the verifiers read `Lagrange.Resource.Verification` and Ash only.
- `Lagrange.Examples.Sequence.resource/2` (`verification/FR-018`) compares each step with the transition model. It does not check that every state is reached.
- `Lagrange.Examples.Properties.runs/0` reads one `:stream_data, :max_runs` for the whole run (`verification/FR-019`).
- `LagrangeTestKit` has no assertion helper for Ash errors (`git grep "def assert_forbidden\|def assert_invalid" packages` is empty).
- `Gatehouse.Bookkeeping` already merges and ratchets keyed ceilings by first word (`bookkeeping.ex:58-82`). `Gatehouse.Bookkeeping.Raises` refuses a raised row without a `# change:` tail.
- `LagrangeWeb.Surface.Test` derives suites only for the generic renderers (`verification/FR-029`). The `:screen` kind (`testing/FR-1013`) has no product user and is being removed (`remove-the-record-screen`).

RESHER at `cd334711`, counted 2026-11-14 by splitting each test file into blocks at its `describe`, `test`, `setup` and helper headers and classifying each test body by the errors and words it asserts (method and per-file table: RESHER change 190, design):

| Kind of test body left after RESHER's 151, 154 and 183 | Lines | Blocks |
|---|---:|---:|
| happy path, domain | 12 064 | 861 |
| refusal, domain | 5 172 | 347 |
| policy, domain | 3 575 | 192 |
| another tenant, domain | 2 119 | 124 |
| property | 609 | 29 |
| screen flow | 8 987 | 573 |
| screen refusal, policy, another tenant | 2 821 | 171 |
| browser, components, other web | 4 915 | 373 |
| gates and tools | 3 116 | 280 |

The in-file setup is 27 378 lines: 12 753 in 2 026 helper functions, 8 812 in preludes, 3 664 in `setup` blocks and 2 149 in `describe` headers. Support adds 7 218 lines.

## Goals / Non-Goals

Goals: a product gets the derived examples with one product module and one `use` per domain. Each derived kind fails on a seeded fault, even when the fault is the removal of the declaration it derives from. The derived suites cost no more in precommit than the hand-written tests they replace.

Non-Goals: changing what `verification/FR-013` and `FR-014` derive; a new declaration for roles; a browser for the screen suite.

## Decisions

### D1. Move the resource half of the examples kit into `lagrange_resource/test_kit`

The examples that need only a resource move to `lagrange_resource`'s `test_kit/` (`testing/FR-928`): base, derive, given, generator, properties without `Flow.Checks`, sequence, verifiers and the domain suite. Module names and the `use` lines stay. `lagrange_engine`'s copy keeps `steps`, flow subjects and the engine glue, and calls the moved modules. A product reaches them through its `lagrange_resource` dependency in test.

Alternative: a product depends on `lagrange_engine` in test. Rejected because `testing/FR-1088` records the closure it brings, about 25 hex packages. Another alternative was a new package. Rejected because the `verification` section these examples read already lives in `lagrange_resource`.

### D2. One product module, three callbacks

`@behaviour Lagrange.Examples.Product`: `tenant(opts)`, `actor(kind, tenant)` and `tenant_state(tenant, state)`. It also has `actor_kinds/0` and `tenant_states/0`, and names which kind is the member. It is set once in config, `config :lagrange_resource, examples_product: Mod`, and read through the kit's config reader with a per-suite override. The default module wraps `Generators.Accounts` and `Generators.Tenancy`, so platform packages are unchanged (`verification/FR-1233/S2`). The same module serves `Lagrange.TestKit.SignIn` for the screen suite (`fit-the-test-kits-to-a-products-roles-and-members`).

### D3. The matrix: `Ash.can?` and a real call, pinned in a file

For each cell `{resource, action, actor_kind, tenant_state}`, the kit runs `Ash.can?({resource, action}, actor, tenant: t, data: row)` and a real call from the base input. It fails when the two disagree (`verification/FR-1234/S2`). That catches an action whose change or validation contradicts its policy.

The policy itself is checked against `access.matrix`, a committed file. It is tab-separated, `Resource.action  actor_kind  tenant_state  allow|refuse`, under Bookkeeping kind `:lock` keyed by the first three columns. A test that derives its expected value from the same policy it checks proves nothing (`verification/FR-006`). The pin is what makes a loosened policy fail.

`--write` (`mix lagrange.examples.matrix --write`) adds new rows freely. It refuses to turn `refuse` into `allow` without a `# change:` tail, which `Gatehouse.Bookkeeping.Raises` enforces through a `ratchets:` entry with `ratchet: :down` on the allow count per key. A product with its own decision source, such as RESHER's access oracle (RESHER change 154, D5), may pass `expected: fun` instead of the file. Its expected values then come from that oracle, and the file is not read.

Alternative: derive the expected value from the policies. Rejected because that is the tautology above. Another alternative was hand-written role tables per resource, which is what the product writes today.

### D4. Constraint refusals from `Ash.Resource.Info`

For each accepted attribute and argument, the kit reads `allow_nil?` and the type constraints (`max_length`, `min_length`, `match`, `one_of`, `min`, `max`). It draws the smallest breaking value, such as `max_length + 1` characters, a value outside `one_of`, or `nil`. It submits the base input with that one value. It expects `%Ash.Error.Invalid{}` with an error on the field, and checks that the resource has no new row. The message is rendered through the product's error translator in each locale the web app ships (the locale list of `verification/FR-031`). An untranslated message fails (`verification/FR-1235/S2`).

Identities come from `Ash.Resource.Info.identities/1`. The duplicate example builds one row through the create action with the base input, then a second with the same identity values and fresh other values, and expects the error on the identity's keys with one row left (`verification/FR-1235/S4`). The read-back example reads the written row by primary key through the primary read and compares each accepted attribute with its input after `Ash.Type.cast_input/3`. An attribute a change sets after input is listed in the summary and not compared (`verification/FR-1235/S5`). An identity with `eager_check?` and one without both count: the second checks the database constraint.

### D5. The derived-key lock

After a domain suite, the kit writes the keys it derived to `derived.lock`. The lock is under Bookkeeping kind `:register`, one key per row, and rows only join. A key in the lock that the run did not derive fails the run (`verification/FR-1236/S1`). Removing a row needs a `# change:` tail, which the register's history check enforces. This is the fault oracle for a removed declaration: the derived example goes, and its lock row does not.

### D6. Screen actions

`use LagrangeWeb.ScreenActions, route: "/notes", control: "[data-action]", map: &Mod.control/1`. The map function turns a control's attributes into `{resource, action, record_id}`. RESHER's `data-action="<key>.<intent>"` is one such map. The suite mounts the route as each actor kind through `Lagrange.TestKit.SignIn.live_as/4`. It compares the controls drawn with `Ash.can?`, presses each allowed one, and checks that the action ran, through a row change or the action's notification. It sends each refused event directly with `render_click/3` and asserts no row change and a refusal through `assert_forbidden/1` (`testing/FR-1262`). It reads a disabled control's reason from its `title` or its `aria-describedby` text.

### D7. Reachability and undeclared moves

`Sequence.resource/2` gains two checks. The first is a breadth-first walk over the transition table from the initial states. A declared state that the walk does not reach fails at once, with no draws (`verification/FR-1238/S1`). The second runs after each drawn step: a stored state pair outside the table fails (`verification/FR-1238/S2`). The walk also seeds the draws with one path to each state, so coverage does not depend on the profile's count.

### D8. Cost per gate

The base tenant and actor of each kind are built once per tier, in `setup_all` of a shared module (`LagrangeTestKit.Fixtures.once/2`, `make-tests-fast-by-construction`), and used read-only. Each example that writes makes its own tenant. A `:gate` profile key (`:precommit`, `:prepush`, `:nightly`) sets the property count and the matrix's real-call mode. Precommit's suite selection is the gatehouse affected-test lane (`verification/FR-069`), keyed by the resources a diff touches.

The cost of a run is reported per suite in the run's summary, so `time.ceiling` (`testing/FR-1102`) ratchets it like any file.

### D9. Laws and action laws

`LagrangeTestKit.Laws.assert_laws(domains, opts)` lists the properties each resource derives:

- invariants (`testing/FR-1050`), which wait for `declare-invariants-once`;
- outcome properties (`verification/FR-016`);
- sequence properties (`verification/FR-018`, D7);
- the two action laws.

It runs them under one profile, and it fails a declaration that has no property (`testing/FR-1264/S1`). `idempotent` and `inverse` are two entities in the `invariants` section. `inverse` takes a `measure` expression evaluated on the row before `:do` and after `:undo`. Both are verified at compile time: the actions must exist and accept the drawn input.

### D10. Hand-written lines per resource

`mix lagrange_test_kit.hand_lines` reads the resources of the product's domains. It counts each test file's lines toward every resource whose module name, last segment in backticks, or code interface function the file mentions. Modules that `use` a derived suite are skipped. The task writes `hand_lines.ceiling`. Gatehouse adds `**/hand_lines.ceiling` to the default `keyed:` kinds and to the default `ratchets:` with `ratchet: :down`. A file that names no resource counts toward the row `(none)`, so gates and tools tests stay visible.

### D11. One scope per test

`use LagrangeTestKit.Scope` adds a `setup` that calls the product module's `tenant/1` and `actor/2` (D2) with the `@tag actor:` kind, and puts `tenant`, `actor` and `scope` in the context. `scope` is an `Ash.Scope` struct, so an action takes it as `scope: scope` instead of `tenant:` and `actor:`. Builders read the scope from the test context they are given, never from the process dictionary. The action under test is called with `scope:`, so an isolation test still names the tenant it crosses (`testing/FR-1266/S2`).

Alternative: a process-wide actor and tenant, as `Ash.set_actor` once did. Rejected because a call that forgets its tenant would pass in a test and fail in production, and because isolation tests would cross tenants without saying so.

### Reuse record

Candidates read before choosing:

- `Lagrange.Examples.Domain`, `Derive`, `Generated`, `Given`, `Sequence`, `Properties`: reused and moved in D1, D7 and D9.
- `LagrangeTestKit.TenantIsolation`: kept for row-level security proofs. The matrix's another-tenant cells do not replace it.
- `LagrangeTestKit.Seed`: the `given` builder of D2 seeds through `seed!/3` with `tenant:` (`testing/FR-1087`).
- `Lagrange.TestKit.SignIn`: used by D6.
- `LagrangeWeb.Surface.Test`: not reused, because its registry is per generic renderer.
- `Gatehouse.Bookkeeping`, `Raises` and `Lower`: reused for the matrix, the lock and the ceiling.
- `Gatehouse.Complexity` `test_lines_per_declaration`: kept as a report. D10 adds the per-resource row that fails.
- `mix lagrange_test_kit.untested_actions`: kept, and the derived suites count as callers.

### Enforcement

| Rule | Mechanism |
|---|---|
| A matrix row loosens only with a change | the `ratchets:` entry on `access.matrix` |
| A derived key leaves only with a change | register history on `derived.lock` |
| A resource's hand lines only fall | the keyed `hand_lines.ceiling` with `ratchet: :down` |
| A declaration with no property | `assert_laws/2` fails |
| An unknown action in a law | compile-time verifier |

## Risks / Trade-offs

- [The matrix grows with actions × kinds × states. RESHER would have about 300 actions × 6 kinds × 3 states, about 5 400 cells.] → `Ash.can?` checks all cells, and precommit makes a real call only per action and decision (D8). A product may list the tenant states that apply only to writes.
- [`Ash.can?` with `data:` may run a query per cell.] → The base row is built once per action, and `can?` runs with `run_queries?: true` only for cells whose policies read the row.
- [The lock and matrix files churn on every new action.] → Rows only join without review, and only a loosening or a removal needs a tail.
- [Constraint refusals duplicate what Ash already guarantees.] → They catch the product's own fault: a change that runs before validation and rewrites the value, or an argument that maps around the attribute (`verification/FR-1235/S1`). A constraint Ash enforces with no product code in between still costs one call.
- [Moving the kit half may break `lagrange_engine`'s suites.] → The move keeps module names, and task 1.3 runs the engine's suite before and after.

## Migration Plan

1. Move the kit half and run both packages' suites (tasks 1.x).
2. Land the product module with the platform default, and check that the platform's derived examples are unchanged.
3. Add the matrix, the constraint refusals, the lock, reachability and the cost profile. `lagrange_kernel` is the first user.
4. Add the helpers, the screen suite, the laws and the ceiling.

Rollback: each step is additive behind a `use` or a config key. Removing the product module returns a product to no derived examples.

## Open Questions

- Whether `access.matrix` sits beside `test.ceiling` per package or per app in a product. Either path works with the same globs.
