## Context

See proposal.md, Why. Facts read on `origin/main` `0d7a4bad5`:

- `Lagrange.Examples.Domain` (`packages/lagrange_engine/test_kit/lagrange/test_kit/examples/domain.ex`) derives a companion for every action of a domain that no written companion covers. It holds the base of `verification/FR-059` and the examples `Lagrange.Examples.Derive` builds: another tenant, a missing row, each `forbid_if`, and each illegal start state from both the `verification` section's `transition` and `AshStateMachine` transitions (`derive.ex:180-200`).
- `Lagrange.Examples.Generated` and `Lagrange.Examples.Given` compile only when `Lagrange.Platform.TestSupport.Generators.Accounts` is loaded. The actor is always `:member` of a tenant built by `Generators.Tenancy`. `refused?/2` skips an action a member is refused, so a role that only admins hold is never derived.
- Only `runner.ex`, `step.ex`, `steps.ex`, `properties.ex` (through `Flow.Checks`) and `domain.ex` (through `Engine.Test.Glue`) reference `Lagrange.Engine`. Base, derive, given, generator, sequence and the verifiers read `Lagrange.Resource.Verification` and Ash only.
- Corrected on `origin/main` `61469e52a` (lane derive1-1125): `examples.ex` (the companion macro, `Engine.Test.Glue` in its `setup`) and `examples/verifiers/paths.ex` (`Step.flow?/1`, `Step.paths/1`) reference the engine too, and `runner.ex` binds the clock through `Lagrange.Engine.Clock.Fake`. The resource half also needs `info.ex`, `literal.ex`, `fakes.ex` and `generated.ex` (the "base"). `lagrange_resource` compiles before `lagrange_kernel`, so a guard on `Generators.Accounts` there would leave `Generated` and `Given` undefined: the platform default must be found at run time, not at compile time.
- The engine's examples suites live in `packages/lagrange_engine/test/promoted/specify_code_with_contracts_and_examples/` and `test/lagrange/verification/`; there is no `test/lagrange/examples/` in `lagrange_engine`.
- `Gatehouse.Bookkeeping.Raises` compares the first value of a row as an integer (`raises.ex` `above?/2`), so a `refuse` to `allow` row is no raise to it, and its `ratchets:` default is empty. A removed register row cannot carry a `# change:` tail, and no check reads a register's history.
- `lagrange_test_kit` does not depend on `lagrange_resource` (`packages/lagrange_test_kit/mix.exs`), so it cannot read a resource's `invariants`, `verification` or the product module; `lagrange_resource`'s `test_kit/` already holds `Lagrange.TestKit.*` modules (`pool_size.ex`, `source.ex`).
- `testing/FR-1050`'s invariants kit is `Lagrange.Resource.Test.Invariants` in `lagrange_resource`'s `test/support/`, compiled only when `lagrange_resource` is the project under test.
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

## Baseline (task 1.1)

Measured 2026-11-25 on 130.17.17.61, load 80 to 120, `nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/promoted/specify_code_with_contracts_and_examples test/lagrange/verification test/promoted/derive_surface_tests_from_declarations/flow_steps_test.exs test/lagrange/engine/flow/pinned_settings_test.exs test/lagrange/engine/flow/tenant_settings_test.exs test/lagrange/engine/flow/run_subject_test.exs test/lagrange/engine/port/run_internals_test.exs --max-cases 2` in `packages/lagrange_engine` (the examples suites and every test that calls `Lagrange.Examples.Given`):

| Tree | Tests | Run time |
|---|---:|---:|
| `origin/main` `61469e52a`, before the move | 48 | 92.5 s |
| after the move (task 1.2), same command | 48 | 99.5 s, 66.5 s on a rerun at load 100 |

The derived-example count is the same 48; the run times are within the load's spread.

MEASURED 2026-11-25 (task 4.3), `packages/lagrange_kernel/test/lagrange/examples/kernel_domains_test.exs`: the tenancy domain under the domain suite with `derive:` and `lock:`, and its `ExportRun` and `ExportDownload` under the matrix (2 actor kinds, 1 tenant state; 29 matrix rows, 36 lock keys). 38 tests. `LAGRANGE_GATE=prepush`: 29.4 s, every resource run. `LAGRANGE_GATE=precommit`: 44.9 s wall at load 110, with the 37 runs of resources this diff does not touch skipped and named. `Tenant` stays out of the matrix: its boolean `house?` identity defeats row seeding (`keep-a-derived-example-apart-from-its-base-row`), and `Tenant.rename` is skipped in the domain suite because the row it renames is a tenant the scope's member does not belong to.

## Goals / Non-Goals

Goals: a product gets the derived examples with one product module and one `use` per domain. Each derived kind fails on a seeded fault, even when the fault is the removal of the declaration it derives from. The derived suites cost no more in precommit than the hand-written tests they replace.

Non-Goals: changing what `verification/FR-013` and `FR-014` derive; a new declaration for roles; a browser for the screen suite.

## Decisions

### D1. Move the resource half of the examples kit into `lagrange_resource/test_kit`

The examples that need only a resource move to `lagrange_resource`'s `test_kit/` (`testing/FR-928`): the companion macro (`examples.ex`), derive, generated (the base), given, generator, info, literal, fakes, runner, properties, sequence, `verifiers/paths.ex` and the domain suite. Module names and the `use` lines stay. `lagrange_engine`'s test kit keeps the flow-step half, renamed `Lagrange.Engine.Test.ExampleStep` and `ExampleSteps` so that they fall under the engine's own boundary once `Lagrange.Examples` (the boundary that classified them) lives in `lagrange_resource`; no caller outside the engine's test kit names them. The companion tooling (lint, coverage, formatter, report, tautology, overlap, hand_made, runs_lint) reads only `lagrange_resource` and moves with the rest. A product reaches the moved modules through its `lagrange_resource` dependency in test.

What the moved modules need of a flow engine goes through one behaviour, `Lagrange.Examples.Flows`: `flow?/1`, `run_step/4`, `run_steps/3`, `pin/1`, `inputs/3`, `problems/3` and `sandbox/1`. `lagrange_engine` implements it in `Lagrange.Engine.Test.ExampleFlows` and names it in its test application env as `examples_flows:`, which the kit reads through `Lagrange.Config.gathered/1`. With no engine loaded, every subject is a resource action, and an `at:` or `steps` example fails naming the missing engine.

Alternative: a product depends on `lagrange_engine` in test. Rejected because `testing/FR-1088` records the closure it brings, about 25 hex packages. Another alternative was a new package. Rejected because the `verification` section these examples read already lives in `lagrange_resource`.

### D2. One product module, three callbacks

`@behaviour Lagrange.Examples.Product`: `tenant(opts)`, `actor(kind, tenant)` and `tenant_state(tenant, state)`. It also has `actor_kinds/0`, `tenant_states/0` and `member/0`, the kind a base example runs as. Optional: `scope(tenant, actor)` (what an action takes as `scope:`, default a `Lagrange.Scope`), `sandbox(tags)`, and `probe_tenant/0`, an unsaved tenant for the compile-time check that the member is refused. It is set once in config, `config :lagrange_resource, examples_product: Mod`, read through `Lagrange.Config`, with `product:` on a suite or companion as the override. A kind the callback cannot build fails naming the kind and `actor/2`.

The default module, `Lagrange.Platform.TestSupport.ExamplesProduct`, wraps `Generators.Accounts` and `Generators.Tenancy` in `lagrange_kernel`'s test kit, beside the generators it calls, and `lagrange_kernel` names it in its test application env as `examples_product:`, the key the kit falls back to (`Lagrange.Config.seam!/2`'s pattern). So platform packages are unchanged (`verification/FR-1233/S2`). The screen suite signs in through a `sign_in:` function, default `Lagrange.TestKit.SignIn.sign_in/3`: the product module builds actors, and a product's sign-in may need more than an actor (`fit-the-test-kits-to-a-products-roles-and-members`).

### D3. The matrix: `Ash.can?` and a real call, pinned in a file

For each cell `{resource, action, actor_kind, tenant_state}`, the kit runs `Ash.can?({resource, action}, actor, tenant: t, data: row)` and a real call from the base input. It fails when the two disagree (`verification/FR-1234/S2`). That catches an action whose change or validation contradicts its policy.

The policy itself is checked against `access.matrix`, a committed file. It is tab-separated, `Resource.action  actor_kind  tenant_state  allow|refuse`, under Bookkeeping kind `:lock` keyed by the first three columns. A test that derives its expected value from the same policy it checks proves nothing (`verification/FR-006`). The pin is what makes a loosened policy fail.

`use Lagrange.Examples.Matrix, domain: D` defines one test per resource. `mix lagrange.examples.write` runs the suites with writing on: new rows join freely, and a row that turns from `refuse` to `allow` is written only with `--change <id>`, which ends it in `# change: <id>`; without it the run fails naming the row and the file keeps it (`verification/FR-1234/S4`). A hand edit is caught by the gate: `Gatehouse.Bookkeeping.Raises` reads `refuse` to `allow` as a raise, and the default `ratchets:` holds `**/access.matrix` with `ratchet: :down`. A product with its own decision source, such as RESHER's access oracle (RESHER change 154, D5), may pass `expected: fun` instead of the file. Its expected values then come from that oracle, and the file is not read. `written:` maps a cell to a companion's example, which runs instead of the derived cell (`verification/FR-1234/S5`).

Alternative: derive the expected value from the policies. Rejected because that is the tautology above. Another alternative was hand-written role tables per resource, which is what the product writes today.

### D4. Constraint refusals from `Ash.Resource.Info`

A domain suite derives these with `derive: [:constraints, :identities, :read_back]`, so the platform's existing suites keep their example count until they opt in. For each accepted attribute and argument, the kit reads `allow_nil?` and the type constraints (`max_length`, `min_length`, `match`, `one_of`, `min`, `max`). It draws the smallest breaking value, such as `max_length + 1` characters, a value outside `one_of`, or `nil`. It submits the base input with that one value. It expects `%Ash.Error.Invalid{}` with an error on the field, and checks that the resource's rows did not change. The message is looked up in each locale the product module names, through its optional `locales/0` and `translate(msgid, vars, locale)`; a missing message fails naming the locale and the msgid (`verification/FR-1235/S2`). A derived refusal runs on its own, not after the base example, so a fixed base input cannot collide with an identity.

Identities come from `Ash.Resource.Info.identities/1`. The duplicate example builds one row through the create action with the base input, then a second with the same identity values and fresh other values, and expects the error on the identity's keys with one row left (`verification/FR-1235/S4`). It catches an identity that is declared but no longer enforced (no unique index, no `eager_check?`); an identity removed from the resource removes its example, which the lock of D5 catches. The read-back example reads the written row by primary key and compares each accepted attribute with its input after `Ash.Type.cast_input/3`. An attribute a `set_attribute` or `atomic_update` change sets is listed in the summary and not compared (`verification/FR-1235/S5`).

### D5. The derived-key lock

A domain suite with `lock: path` gets one more test, `derived keys hold the lock`, comparing the keys it derives with the file. The lock is under Bookkeeping kind `:register`, one key per row, and rows only join. A key in the lock that the run did not derive fails the run, naming the key and the field or example it came from (`verification/FR-1236/S1`). A removed row could carry no tail, so a key leaves by its row ending in `# change: <id>`, written by `mix lagrange.examples.write --change <id>`: the row stays as the record of the change that retired it, and fails nothing. This is the fault oracle for a removed declaration: the derived example goes, and its lock row does not.

### D6. Screen actions

`use LagrangeWeb.ScreenActions, route: "/notes", control: "[data-action]", map: &Mod.control/1`. The map function turns a control's attributes into `{resource, action, record_id}`. RESHER's `data-action="<key>.<intent>"` is one such map. In one fresh tenant seeded by `seed:`, the suite mounts the route as each actor kind, signed in by `sign_in:` (default `Lagrange.TestKit.SignIn.sign_in/3`), through the test module's `@endpoint`. It compares the enabled controls drawn with `Ash.can?`, both ways. It sends each event another kind's screen draws and this kind is refused directly with `render_click/3`, before any press, and asserts no row change and a refusal through `assert_forbidden/1` (`testing/FR-1262`). It presses each allowed control and checks, through Ash's action telemetry, that its action ran and no other write. It reads a disabled control's reason from its `title` or its `aria-describedby` text.

### D7. Reachability and undeclared moves

`Sequence.resource/2` gains two checks. The first is a breadth-first walk over the transition table from the initial states. A declared state that the walk does not reach fails at once, with no draws (`verification/FR-1238/S1`). The second runs after each drawn step: a stored state pair outside the table fails (`verification/FR-1238/S2`). The walk also seeds the draws with one path to each state, so coverage does not depend on the profile's count.

### D8. Cost per gate

The matrix builds the tenant and actor of each kind and state once per resource check and uses them read-only for `Ash.can?`. Each real call makes its own tenant. The gate is `gate:` on the suite, else the `LAGRANGE_GATE` environment variable, else `config :lagrange_resource, Lagrange.Examples, gate:`, else `:prepush` (`Lagrange.Examples.Gate`); it sets the matrix's real-call mode, and `runs: [precommit:, prepush:, nightly:]` under the same config the property count, refused unless the counts rise from gate to gate. Under `:precommit`, a resource whose source is not among the touched files (`touched:`, else `Gatehouse.Touched` when loaded) is skipped and named. Lagrange's own precommit runs no package suites, so this selection serves a product's gate.

The cost of a run is reported per suite in the run's summary, so `time.ceiling` (`testing/FR-1102`) ratchets it like any file.

### D9. Laws and action laws

`Lagrange.TestKit.Laws.assert_laws(domains, opts)`, in `lagrange_resource`'s test kit (the Context: `lagrange_test_kit` cannot read a resource's declarations), lists the properties each resource derives:

- invariants (`testing/FR-1050`), through `Lagrange.Resource.Test.Invariants` when it is loaded, given `invariants: [tenant:, inputs:]`; that kit is still test support, so a product's invariants have no property until it ships;
- outcome properties (`verification/FR-016`);
- sequence properties (`verification/FR-018`, D7);
- the two action laws.

It runs them under one profile, and it fails a declaration that has no property (`testing/FR-1264/S1`). `idempotent` and `inverse` are two entities in the `invariants` section. `inverse` takes a `measure` expression evaluated on the row before `:do` and after `:undo`. Both are verified at compile time: the actions must exist and accept the drawn input.

### D10. Hand-written lines per resource

`mix lagrange_test_kit.hand_lines` reads the resources of the product's domains. It counts each test file's lines toward every resource whose module name, last segment in backticks, or code interface function the file mentions. Modules that `use` a derived suite are skipped. The task writes `hand_lines.ceiling`. Gatehouse adds `**/hand_lines.ceiling` to the default `keyed:` kinds, `**/access.matrix` as `:lock` and `**/derived.lock` as `:register`, and the first two to the default `ratchets:` with `ratchet: :down`; Lagrange's own `.gatehouse.exs` names the same. Without `--write` the task fails naming each resource above its row. A file that names no resource counts toward the row `(none)`, so gates and tools tests stay visible.

### D11. One scope per test

`use Lagrange.TestKit.Scope`, in `lagrange_resource`'s test kit for the reason of D9, adds a `setup` that calls the product module's `tenant/1` and `actor/2` (D2) with the `@tag actor:` kind, and puts `tenant`, `actor` and `scope` in the context. `scope` is a `Lagrange.TestKit.Scope` struct implementing `Ash.Scope.ToOpts`, so an action takes it as `scope: scope` instead of `tenant:` and `actor:`; `as/2` and `elsewhere/1` build its siblings. The builder `build(context, resource, attrs)` reads the tenant from the test context it is given, never from the process dictionary. The action under test is called with `scope:`, so an isolation test still names the tenant it crosses (`testing/FR-1266/S2`).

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
| A matrix row loosens only with a change | the writer's `--change`; `Raises` reads `refuse` to `allow` under the `ratchets:` entry on `access.matrix` |
| A derived key leaves only with a change | the suite's lock test; a retired row ends in `# change:` |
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
