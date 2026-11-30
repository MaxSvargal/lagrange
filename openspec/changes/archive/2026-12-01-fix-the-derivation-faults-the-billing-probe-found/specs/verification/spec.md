## ADDED Requirements

### Requirement: `verification/FR-9111` - an identity example follows how the action treats the identity

For each identity of a resource and each create action, the kit SHALL derive the identity example from how that action treats the identity. When the action upserts on the identity (`upsert? true` with `upsert_identity` naming it), the kit SHALL derive `<identity>/upsert` in place of `<identity>/duplicate`: a create, then a second create with the same identity values and fresh other values, expecting the second call to succeed with the first row's primary key, exactly one row holding the identity values, and every attribute outside the action's `upsert_fields` equal to the first row's. When a key of the identity is neither accepted by the action nor the tenant attribute filled from the scope, the kit SHALL derive no example for that identity and SHALL name the identity, the action and each such key in the run's summary. When the action upserts on another identity whose keys are all keys of this identity or the tenant attribute, so that the second create meets the upsert, the kit SHALL derive no duplicate and SHALL name both identities in the summary. Any other identity SHALL keep the duplicate example of `verification/FR-1235`.

#### Scenario: an upsert keeps one row {#verification/FR-9111/S1}
- **GIVEN** a fixture resource `Code` with identity `unique_key` on `[:key]` and a create `:seed` with `upsert? true`, `upsert_identity :unique_key` and `upsert_fields [:label]`, in a suite with `derive: [:identities]`
- **WHEN** the suite runs
- **THEN** the derived `Code.seed/unique_key/upsert` example passes, and the suite holds no `Code.seed/unique_key/duplicate` key

#### Scenario: an upsert that writes a second row fails {#verification/FR-9111/S2}
- **GIVEN** the resource of S1 whose `:seed` holds a change that appends a fresh suffix to `key` before the insert
- **WHEN** the suite runs
- **THEN** `Code.seed/unique_key/upsert` fails, naming `unique_key` and the second row's primary key, which differs from the first row's

#### Scenario: a key the action does not take is reported {#verification/FR-9111/S3}
- **GIVEN** a fixture resource `Charge` with identity `unique_payment` on `[:provider, :ref]` and a create `:open` that accepts `:provider` and not `:ref`
- **WHEN** the suite runs
- **THEN** no `Charge.open/unique_payment` example is derived, the summary names `unique_payment`, `:open` and `:ref`, and no test of the suite fails

#### Scenario: an identity the upsert answers is reported {#verification/FR-9111/S4}
- **GIVEN** a fixture resource `Account` with identities `one_per_provider` on `[:tenant_id, :provider]` and `unique_customer` on `[:provider, :customer_ref]`, and a create `:ensure` that upserts on `one_per_provider`
- **WHEN** the suite runs
- **THEN** `Account.ensure/one_per_provider/upsert` is derived and passes, no `Account.ensure/unique_customer/duplicate` is derived, and the summary names `unique_customer` answered by the upsert on `one_per_provider`

### Requirement: `verification/FR-9112` - a row a derived example needs meets the database's checks

The kit SHALL build each row a derived example needs (the base example's row, its required parents and each row `given:` names) through the first builder that applies: the product module's optional `seed(resource, attributes, tenant)` for a resource the product lists under the optional `seeds/0`; else the generator the configured `generators:` namespace holds for the resource; else the seed of `Ash.Generator`. Each attribute the example sets SHALL hold the example's value whichever builder made the row. When a resource declares a database check constraint (`check_constraints` of `AshPostgres`) and neither the product nor a generator builds it, each action whose base needs such a row SHALL be named as unbuildable in the run's summary, with the resource and each constraint's name, and SHALL NOT be run.

#### Scenario: a product's seed meets the check {#verification/FR-9112/S1}
- **GIVEN** a Postgres fixture resource `Grant` with the check `left_within_bought` (`left >= 0 AND left <= bought`), an update `:draw`, and a product module that lists `Grant` under `seeds/0` and whose `seed/3` sets `left` to `bought`
- **WHEN** a domain suite runs over `Grant`
- **THEN** `Grant.draw/generated` passes and every example derived from it runs

#### Scenario: a check no builder answers is unbuildable, not failed {#verification/FR-9112/S2}
- **GIVEN** the resource of S1 and a product module with no `seeds/0`, and no generator for `Grant`
- **WHEN** the suite compiles and runs
- **THEN** the summary names `Grant.draw` as unbuildable with `left_within_bought`, no `Grant.draw` test is defined, and no test fails with the check's message

#### Scenario: the example's own value survives the product's seed {#verification/FR-9112/S3}
- **GIVEN** the product of S1 and an update `:close` of `Grant` that may start only from `state :open`
- **WHEN** the derived `Grant.close/from_closed` example runs
- **THEN** the row it acts on holds `state :closed`, and the example passes with the action's invalid error on `:state`

### Requirement: `verification/FR-9113` - a base example that fails is reported once, as the cause

When the base example of an action fails, each example derived from that base SHALL fail with a message that names the base example's key and the base's error, SHALL NOT run its own action, and SHALL NOT report an expectation of its own. The base example SHALL fail with its own error. An example derived from a base that passes SHALL run and report as before.

#### Scenario: one failing base names itself in every derived failure {#verification/FR-9113/S1}
- **GIVEN** a fixture resource `Order` whose create `:place` holds a change that raises `Ash.Error.Query.NotFound` on every call, in a suite with `derive: [:constraints, :read_back]`
- **WHEN** the suite runs
- **THEN** `Order.place/generated` fails naming `NotFound`, and `Order.place/another_tenant`, `Order.place/title/max_length` and `Order.place/read_back` each fail with a message that names `Order.place/generated` and `NotFound` and does not say "expected the invalid error"

#### Scenario: a derived example of a passing base keeps its own failure {#verification/FR-9113/S2}
- **GIVEN** the resource of S1 with the raising change replaced by one that truncates `title` to 80 characters
- **WHEN** the suite runs
- **THEN** `Order.place/generated` passes and `Order.place/title/max_length` fails with its own message naming `title` and the row written

### Requirement: `verification/FR-9114` - a product module is checked when its suite compiles

A derived suite that takes `product:` SHALL check, when it compiles, that the module is loaded, declares `@behaviour Lagrange.Examples.Product` and exports each required callback of that behaviour. Otherwise the compile SHALL fail with an error naming the module and either the missing behaviour or each missing callback. The same check SHALL apply to the module the config names when the suite names none. A module that passes the check SHALL compile and run as before.

#### Scenario: a missing callback fails the compile {#verification/FR-9114/S1}
- **GIVEN** a fixture module `HalfProduct` that declares `@behaviour Lagrange.Examples.Product` and defines every required callback except `tenant_states/0`
- **WHEN** a domain suite with `product: HalfProduct` is compiled
- **THEN** the compile fails with an error naming `HalfProduct` and `tenant_states/0`, and no companion test module is defined

#### Scenario: a module without the behaviour fails the compile {#verification/FR-9114/S2}
- **GIVEN** a fixture module `LooseProduct` that defines every callback and declares no behaviour
- **WHEN** a domain suite with `product: LooseProduct` is compiled
- **THEN** the compile fails with an error naming `LooseProduct` and `@behaviour Lagrange.Examples.Product`

#### Scenario: the configured module is checked too {#verification/FR-9114/S3}
- **GIVEN** `config :lagrange_resource, examples_product: HalfProduct` and a domain suite with no `product:`
- **WHEN** the suite is compiled
- **THEN** the compile fails naming `HalfProduct` and `tenant_states/0`

### Requirement: `verification/FR-9115` - only a constraint that can refuse a value is a refusal candidate

The kit SHALL treat as a refusal candidate only a constraint that can refuse a value. For the types Ash defines, the kit SHALL hold, as data, the constraints that only cast, trim, shape or store a value (`allow_empty?`, `trim?`, `precision`, `scale`, `storage_type`, `cast_dates_as`, `timezone`, `storage`, `remove_nil_items?`, `empty_values`, `unsafe_to_atom?`), and SHALL neither derive an example for them nor name them in the summary. Every other constraint, including each constraint of a type the product defines, SHALL be broken by a derived example or named in the summary as one the generator cannot break, as `verification/FR-1235` says.

#### Scenario: a casting constraint adds no summary entry {#verification/FR-9115/S1}
- **GIVEN** a fixture create that accepts `due_at`, a `:utc_datetime_usec` attribute with `cast_dates_as:` and `timezone:` set, in a suite with `derive: [:constraints]`
- **WHEN** the suite runs
- **THEN** the summary holds no entry for `due_at`, and the suite derives no `due_at` refusal

#### Scenario: a value constraint of an Ash type is still reported {#verification/FR-9115/S2}
- **GIVEN** the create of S1 also accepting `tags`, a `{:array, :string}` attribute with `nil_items?: false`
- **WHEN** the suite runs
- **THEN** the summary names `tags` and `nil_items?` as a constraint the generator cannot break

### Requirement: `verification/FR-9116` - the member-refused check runs in the product's scope

The compile-time check of `verification/FR-1233` that a member is refused before any data is read SHALL ask `Ash.can?` with the scope the product module's `scope/2` returns for the probe tenant and the member, and SHALL use `%Lagrange.Scope{}` only when the product defines no `scope/2`. An action SHALL be named in the summary as refused to a member only when that check answers false.

#### Scenario: a policy that reads the product's scope admits the member {#verification/FR-9116/S1}
- **GIVEN** a fixture product whose `scope/2` returns a scope carrying the member's desk in its shared context, and a resource whose create policy authorizes only an actor whose shared context carries a desk
- **WHEN** a domain suite over that resource compiles and runs
- **THEN** the summary does not name the create as refused to a member, and its base example passes

#### Scenario: a policy that refuses every actor is still named {#verification/FR-9116/S2}
- **GIVEN** the product of S1 and a second create whose policy forbids every actor
- **WHEN** the suite compiles
- **THEN** the summary names that create as refused to a member

### Requirement: `verification/FR-9117` - the another-tenant example runs as an actor that tenant policies bind

A product module MAY name, with the optional callback `crosses_tenants/0`, the actor kinds its policies let act in any tenant. The derived `another_tenant` example SHALL run as the member kind of another tenant when `crosses_tenants/0` does not name the member kind; otherwise it SHALL run as the first kind of `actor_kinds/0` that is neither named there nor `:anonymous`, and its key SHALL stay `another_tenant`. When every kind is named there, the kit SHALL derive no `another_tenant` example and SHALL name each action in the summary with the reason that every actor kind crosses tenants. A product with no `crosses_tenants/0` SHALL get the example as before.

#### Scenario: a crossing member hands the example to a bound kind {#verification/FR-9117/S1}
- **GIVEN** a fixture product with `member/0` `:admin`, `actor_kinds/0` `[:admin, :clerk]` and `crosses_tenants/0` `[:admin]`, and a resource whose policies bypass for `:admin` and authorize a clerk only in the clerk's own tenant
- **WHEN** a domain suite runs over its create
- **THEN** the create's base example runs as `:admin` and passes, and its `another_tenant` example runs as a clerk of another tenant and passes, refused

#### Scenario: the bound kind still catches a missing tenant check {#verification/FR-9117/S2}
- **GIVEN** the product and resource of S1 with the clerk's own-tenant check removed from the create policy
- **WHEN** the suite runs
- **THEN** the create's `another_tenant` example fails, naming the row written in the other tenant

#### Scenario: no bound kind is reported {#verification/FR-9117/S3}
- **GIVEN** the product of S1 with `crosses_tenants/0` `[:admin, :clerk]`
- **WHEN** the suite runs
- **THEN** no `another_tenant` example is derived, and the summary names each action of the resource with the reason that every actor kind crosses tenants
