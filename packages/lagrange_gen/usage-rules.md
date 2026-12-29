# LagrangeGen usage rules

## Generators

- Each `mix lagrange_gen.gen.*` task writes its code and a test once; after
  that both belong to the application. A second run changes nothing.
- `lagrange_gen.gen.accounts`: sign-up and sign-in with a password.
- `lagrange_gen.gen.organizations`: organizations, members, roles and
  invitations.
- `lagrange_gen.gen.owner_area`: a password-protected area at `/owner`.
- `lagrange_gen.gen.owner_list RESOURCE`: a table of the resource's rows,
  newest first, on `/owner`.
- `lagrange_gen.gen.entity`, `.field`, `.relation`, `.page`, `.operation`,
  `.acceptance`: see the README's table.

## Tests

Tests stand on `lagrange_test_kit`: its cases, helpers and tiers, one practice to a line.

- **lowest-layer**: test a page through `ConnCase` with a request or a LiveView, not a browser; `as_owner/2` opens the owner area; one `assert_isolated/2` (`LagrangeTestKit.TenantIsolation`) proves every tenant-scoped resource keeps to its tenant, and one `assert_tenant_required/2` that none is read without one; `assert_forbidden/1` and `assert_invalid/2` (`LagrangeTestKit.Refusals`) assert a refusal; `mix lagrange_test_kit.fold` (`run/1`) lists the test helpers that belong in the kit.
- **a-clock-you-move**: code reads `LagrangeApp.Clock.now/0`; a test moves it with `freeze/1` and `advance/1`, never a sleep. (check: sleep)
- **wait-on-events**: `listen/1`, then `assert_event/2` or `refute_event/2`, never a poll; `capture_queries/2` and `trace_queries/2` (import `LagrangeTestKit.Queries`) read the queries a call ran; a wait scales with the host load through `exunit/1` and `repo/1` (`LagrangeTestKit.Load`), never a longer constant. (check: polls)
- **explicit-collaborators**: `with_config/2` and `without_config/2` instead of `Application.put_env`; `allow/2` to lend that configuration to a process the application started; `stub_port/2` and `expect_port/3` for a collaborator behind a port.
- **explicit-environment**: `with_env/1` instead of `System.put_env`.
- **owner-per-test**: `test/test_helper.exs` calls `start_platform/1`, or `start/0` with its settings in `config/test.exs`, never a tree by hand; `DataCase` checks out a sandbox owner per test, so every module is `async: true`; never shared mode. A resource async modules share is claimed with `use Shares` and a `shares:` moduletag. A test that commits uses `committing_tenant/2`, `committed/3` and `delete_tenant!/2` (`LagrangeTestKit.Database`, with the tenant rows in `tenant_table/0`) so it deletes only its own tenants. A count reads only the test's own rows: `own_count/3`, or `written_here/0` in a `where` (`LagrangeTestKit.Queries`), never a bare count. (check: sandbox)
- **seed-state-directly**: `seed!/3` writes the rows a test starts from, not a chain of actions.
- **hermetic**: a test reaches an object store only through the kit: `objects:` in `start_platform/1`, or `objects_env/1` in a suite that starts ExUnit itself, never a store container or a bucket of its own. (advisory: a store container in a test is not scanned)
- **lifecycle-in-the-test**: a test needing a scratch directory is tagged `@tag tmp_dir: Gatehouse.Tests.TmpDir.run()` (a directory of its own per run) and reads `tmp_dir` from its context, never `System.tmp_dir!` and `File.rm_rf`. An expensive fixture is built once per module with `Fixtures.once/2` in `setup_all`; tests read it and never write to it. (check: tmp_dir)
- **quarantine-with-an-owner**: a flaky test gets `@tag :quarantine` with its owner, never a retry or a skip. (check: quarantine)
- **declared-tiers**: `start_platform/1` takes the options of `start/1`; a slow or external test carries its tier's tag. `mix lagrange_test_kit.hand_lines` (`Mix.Tasks.LagrangeTestKit.HandLines.run/1`) holds the hand-written test lines of each resource to a falling ceiling.

## Scoping

- An entity's plan `scope` is `visitor` (the default), `account` or
  `organization` (`LagrangeGen.Plan.scope/1`).
- A `visitor` resource has no authorizer. Its operations filter by
  `visitor_id`, which the controller writes from the session.
- An `account` or `organization` resource comes from
  `LagrangeGen.Resources.Scoped`, with `Ash.Policy.Authorizer` and
  policies that deny anything they do not allow:
  - `account`: create needs an actor; read, update and destroy need the
    row's `user` to be the actor.
  - `organization`: read needs `<App>.Accounts.Checks.Member`; each
    operation needs `{<App>.Accounts.Checks.Role, operation: slug}`. The
    tenant is `organization_id`.
- An `organization` resource also carries `Lagrange.Resource` and a
  `tenant_isolation` block (`isolated?(:by_check)` with a reason), and the
  generated application depends on `lagrange_resource`. `mix ash.codegen`
  creates the row-level tenant policy; it stays inert until the
  application turns the switch on. The policy is created but not enforced
  in a generated application until the follow-up
  `enforce-row-security-in-generated-apps` lands.
- Read and write as the person, passing `actor:` and `tenant:`. Only a
  resource with `Ash.Policy.Authorizer` is safe to read across people.

## Roles

- `<App>.Accounts.Roles` holds the matrix (`LagrangeGen.Accounts.roles/1`):
  - `owner` and `admin` may run every operation;
  - `member` may run every operation except a delete;
  - roles the plan names add to or override these.
- An operation outside an organization entity is not in the matrix and
  is always allowed. A page hides a form the person's role may not run. (advisory: the generated Roles module is tested by the generator's own tests)
- An organization always keeps an owner. Owners and admins manage
  members; only an owner grants or removes `owner`. (advisory: the generated Roles module is tested by the generator's own tests)

## Never hand-edit

- The owner attributes (`visitor_id`, `user_id`, `organization_id`) stay
  `public? false`, so no request parameter can set them.
- Never remove a scoped resource's policies or its authorizer. Change
  what a role may run in `<App>.Accounts.Roles`'s `@matrix`, which the
  `Role` check reads. (advisory: a hand edit of generated policies is not scanned)

## Bump the pin

- Run `mix lagrange.upgrade <ref>`, never a hand edit of `ref:`
  (`platform/FR-075`). `--dry-run` first prints the diff, the upgraders and
  the message without writing. It fetches the ref from the framework
  checkout (`LAGRANGE_PATH`, else `deps/lagrange`), so an unpushed ref
  there works; in `LAGRANGE_PATH` it must be on a branch. It runs
  `mix usage_rules.sync --yes` before the gate when `mix.exs` holds a
  `usage_rules:` config, so the skills change with the pin. (advisory: a hand edit of the ref is caught only when mix.lock disagrees)
- Review the diff and commit with `git commit -F tmp/lagrange_upgrade_message.txt`;
  the task never commits. (advisory: describes what the upgrade task does)
- A step that fails, `precommit` included, puts the tree back as the run
  found it (`platform/FR-349`): tracked and untracked files return, files
  the run added are removed, and `deps/lagrange` returns to the old pin. The
  task prints each path and `refs/lagrange/upgrade/<new8>`, which keeps what
  the run wrote: `git checkout <ref> -- .` brings it back for a look. Fix the
  step, then run the task again. (check: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_restore_test.exs)
- The `encapsulated libraries` step (`LagrangeGen.Encapsulated.Check`,
  `platform/FR-132`) fails on a `lib`, `test` or `config` reference to a
  library a package declares under `lagrange_encapsulates` in its app env.
  Call the package instead; a new package that wraps a library declares it
  there and the step covers it without a change here.
- A framework change that renames a module or moves a config key ships a
  step in its package's `<package>.upgrade` task, keyed with
  `Lagrange.Product.Upgrade.run/4` to the commit that made the change, and
  names it in the package's CHANGELOG.
