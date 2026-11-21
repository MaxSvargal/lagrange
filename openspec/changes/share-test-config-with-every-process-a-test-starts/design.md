## Context

The pins and sources read for this change:

- Lagrange main `8170318af`;
- Axonn `3c750c545`;
- Reelsberry `9cc7d9279`.

`testing/FR-025` gives a test its own configuration through `LagrangeTestKit.Config.with_config/2`. A package reads it through its own reader, which is compiled to the test kit only in the package's `:test` build. `testing/FR-029` resolves the test a process runs as through `LagrangeTestKit.Owner`, along `$callers`, `$ancestors` and the owner key a carrier put. A process that the application started before the test has none of these, so it resolves to no test.

Two defects follow:

- In a product's test build, every Lagrange package but payments is compiled for `:test`. Payments is compiled for `:prod` because billing and hosting declare it without `env: Mix.env()`.
- A test cannot point a running process at itself.

Both products work around them by writing the node's environment.

## Goals / Non-Goals

**Goals:**

- A product test sets payments config with `with_config/2`, in an `async: true` module.
- A product test lends itself to a process the application started, and that process reads the test's config.
- No product test support writes another package's application environment.

**Non-Goals:** see proposal.

## Decisions

### D1. Every payments read goes through `LagrangePayments.Config`

The eleven direct reads become `LagrangePayments.Config.get_env/2`. A source test in the payments suite fails on an `Application.get_env/2,3` or `Application.fetch_env/2` call in `lib` outside `config.ex` and `lib/mix/`.

- **Rejected: moving payments onto `Lagrange.Config`.** That makes payments depend on `lagrange_resource`. `mix lagrange_payments.install` installs payments into a project without the kernel.
- **Rejected: dropping the `Mix.env() == :test` condition and keeping `Code.ensure_loaded?(LagrangeTestKit.Config)` alone.** In a `:prod` build payments does not depend on the test kit, so nothing orders the test kit's compilation first, and the branch taken would depend on compile order.
- **Rejected: a runtime check per read.** It costs a check on every read in production, and it would put a test kit call path into the production build.

### D2. Payments is compiled in the product's environment

- `packages/lagrange_billing/mix.exs` and `packages/lagrange_hosting/mix.exs` declare `lagrange_payments` with `env: Mix.env()`, as they already declare every other Lagrange runtime package.
- A kernel test reads every `packages/*/mix.exs`. It fails on a path dependency on a runtime package (one with `lagrange/1` or `lagrange_extensions` in its `mix.exs`, plus `lagrange_payments`) that lacks `env: Mix.env()`. `lagrange_gen` and `lagrange_test_kit` are tools, so they are exempt.
  - Implemented (2026-11-21): no package `mix.exs` defines `lagrange/1`, so the set is each package whose `mix.exs` names `lagrange_extensions`, plus `lagrange_kernel`, `lagrange_resource` and `lagrange_payments`, as `config_keys_cover_reads_test.exs` reads the runtime packages.
- A `mix lagrange_kernel.upgrade` step adds `env: Mix.env()` to a product dependency on a runtime package that lacks it. It uses `Igniter.Project.Deps.set_dep_option/4` and leaves a declaration that has it unchanged. Axonn is the only product that declares payments itself.
  - Implemented (2026-11-21): `set_dep_option/4` edits the root `mix.exs` only, and Axonn declares payments in `apps/axonn/mix.exs`. The step `Lagrange.Product.Upgrade.runtime_deps_env/1` walks the root and every `apps/*/mix.exs` instead, as `replace_removed_packages/1` does, and is keyed to the task 1.2 commit.

- **Rejected: asking each product to add the option.** Reelsberry does not declare payments; it reaches it through billing. Only the packages' own declarations reach it.
- **Rejected: a wiring finding instead of an upgrade step.** The fix is mechanical, and the upgrader already edits `mix.exs` (`Lagrange.Product.Upgrade.RootPin`).

### D3. `LagrangeTestKit.Owner.allow/2`

`allow(pid_or_name, owner \\ self())` resolves the name and inserts a `{:lent, pid}` row naming the owner into the owner table. Then:

- `lookup/0`, after `owner?/1` and before `cached/0`, returns the owner of the calling process's `{:lent, self()}` row. It does not write the lent process's dictionary, so nothing is left in it after the release.
- `walk/3` treats a pid with a `{:lent, pid}` row as resolving to its owner. A task the lent process starts therefore resolves to the test too.
- `close/1` deletes each `{:lent, pid}` row of the owner and does not stop the process. The application owns it.
- For each repo in the loaded applications' `:ecto_repos`, as `LagrangeTestKit.Queries` reads them, it calls `Ecto.Adapters.SQL.Sandbox.allow(repo, owner, pid)` once the row is in. A `:not_found` answer means the owner holds no connection on that repo and is skipped, and `{:already, _}` means the process is already allowed. The ownership manager drops the allowance when the owner checks in, so the release at the owner's exit covers it (D5).
- When another live owner holds the row, `allow/2` monitors that owner and waits for its exit, then lends. After `:timeout` (default 15 s) it raises an `ArgumentError` naming both tests.
- When the owner exits without `close/1`, the row's owner is no longer `owner?/1`, so `lookup/0` ignores the row and the next `allow/2` replaces it.

Every reader that goes through `Owner.chain/0` sees the lent owner:

- `LagrangeTestKit.Config.override/2`;
- `Lagrange.Resource.Binding`;
- `LagrangeTestKit.Events`.

- **Rejected: `with_config/2`'s shared mode.** It reaches the application's processes only from an `async: false` test, and then it reaches all of them. That serializes every product module that configures a running process, which is what the products do today.
- **Rejected: `LagrangeTestKit.Owner.as/2`.** It runs one call as the test, so the product would have to wrap each callback of its GenServer.
- **Rejected: raising at once on a held process.** Whether two `async: true` modules overlap is a matter of timing, so an immediate raise fails at random. Waiting turns the overlap into a short delay, and the timeout still names a real deadlock.
- **Rejected: `LagrangeTestKit.Config.allow/2`.** Lending changes what the process resolves to for every overlay, not for config alone, so it belongs beside `as/2` and `adopt/2`.

### D4. Enforcement

- Each scenario is in `proposed/contract.yaml`.
- The payments source test and the kernel declaration test run in those packages' suites.
- `mix lagrange_gen.check_tests` already lists a product's `Application.put_env` in a test. Its hint names `with_config/2` and, for a running process, `Owner.allow/2`.

### D5. `allow/2` also lends the SQL sandbox (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). Every Axonn process that needs a test's config also reads the database, so a lend that covers only the config leaves a second call the test can forget, and the process then fails on a connection it does not own. `allow/2` allows the process on each repo where the owner holds a sandbox connection and skips the rest, so the call is safe in a test that checked out no repo. `testing/FR-1465/S4` pins it. Rejected: (b) the test also calls `Ecto.Adapters.SQL.Sandbox.allow/3`, which keeps two calls that must always come together.

### Reuse record

| Candidate | Verdict |
|---|---|
| `LagrangePayments.Config` | Reused; its callers grow from one to twelve |
| `LagrangeTestKit.Owner` table, `owner_of/1`, `close/1` | Extended by one row kind |
| `Ecto.Adapters.SQL.Sandbox.allow/3` | The shape copied: owner, then process; also called by `allow/2` for each checked-out repo (D5) |
| `Gatehouse.Config.lend/1` in `run-the-sync-test-modules-async-and-split-the-long-poles` | Same intent for gatehouse's own seams. Gatehouse does not depend on the test kit, so the two stay separate |
| `Igniter.Project.Deps.set_dep_option/4` | Not used: root `mix.exs` only (D2); the step reuses the upgrader's `mix_files/1` and `dep_name/1` |
| `packages/lagrange_kernel/lib/lagrange/platform_starter.ex:53` | Already writes `env: Mix.env()` for a new product; the guard covers the packages, the upgrade step covers existing products |

## Risks / Trade-offs

- [Compiling payments for `:test` changes its behaviour in a product's suite] → Its `:test` branch reads the node env when no test set a value, which is the `:prod` branch's value. Task 1.2 runs the product suites' payment modules on both builds.
- [Mix rejects two declarations of one dependency with different `env:`] → The guard keeps every in-repo declaration equal, and the upgrade step makes the product's match.
- [A test lends a process and forgets that the application's other callers see its config] → That is the purpose: the process runs as the test until the test exits. A second test waits for the first.
- [A lent process holds a stale row after its owner crashed] → `lookup/0` checks `owner?/1` first, so a dead owner's row is ignored.

## Migration Plan

1. Land D1 and D2, then D3.
2. Products bump the pin and run `mix lagrange_kernel.upgrade`.
3. Each product replaces its node-wide writes with `with_config/2` and `allow/2`, and deletes the seam rows that recorded them.
4. Rollback: the put-and-restore pairs keep working, since the `:test` branch falls back to the node env.

## Open Questions

None.
