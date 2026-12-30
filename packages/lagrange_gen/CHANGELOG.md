# Changelog

## Unreleased

- `mix lagrange.upgrade` refreshes the platform skill copies the product records, in the same run as the pin (`platform/FR-381`).
- `mix lagrange.upgrade` copies deps and `_build` with `-p`, keeping mtimes, so the upgraded tree's precommit does not recompile every dependency on Linux (`coding-loop/FR-2026`).
- `mix lagrange.upgrade` and its `--dry-run`: across a raise of the extension contract's major version, a `points` step prints each `Breaking` entry with an `Affects:` line that lagrange_resource's changelog adds between the refs and that names a callback the product implements (`platform/FR-269`).
- Depends on `lagrange_boundary` at compile time: the package boundary is `use Lagrange.Boundary` with Boundary's checks on, no longer opted out, and exports the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).

- `LagrangeGen.TestHygiene`: the `:link` and `:git_init_branch` rows say `kit: false`, a remedy outside the test kit, and the row type has the optional `kit` key (`testing/FR-055`).
- `mix lagrange_gen.gen.entity` in an app that depends on `lagrange_resource` and configures `examples_product:` also writes the resource's `verification` section, a companion per action and its domain's laws (`verification/FR-1254`). The test of an entity named with a dot (`Stock.Item`) seeds the resource it aliases.
- `mix lagrange_gen.gen.owner_list RESOURCE` puts a table of the resource's rows, newest first, on the owner page at `/owner`, with its test; it adds the owner area when there is none (`platform/FR-273`).
- `mix lagrange.lessons` (`verification/FR-1015`, `FR-1017`) promotes the lessons
  journal's recurring or costly signatures to `openspec/lessons.tsv` and prints a
  capped proposal draft for each; `add` appends a review, agent-correction or CI row
  (`verification/FR-1014`).
- `mix lagrange.lessons` drafts a speed-up for a promoted `slow:<path>` lesson,
  under the same weekly cap: the draft names the test file, its recorded median,
  its budget and `Within.until/2`, `Fixtures.once/2`, `async: true` and
  `Converged` (`verification/FR-1150`). `store:` names the durations store.
- The accounts wiring brings `lib/my_app/accounts/claim.ex` and `roles.ex` in step with the plan whenever the file is still what the generator wrote, read through the formatter (`platform/FR-237`): an entity rescoped to its organization leaves the claim, a new role reaches the matrix. A file a person edited is kept byte for byte; `LagrangeGen.Accounts.stale/3` names it and what the plan wants, and the Igniter wiring prints that as a notice. `mix lagrange_gen.gen.plan` wires the accounts again from the plan it applies, after its entities and operations (`platform/FR-238`), so the claim and the design seeds follow a rescoped entity in the same run; a plan that changes no scope or role changes no account file.
- A plan's page may say `"access": "members"` (`platform/FR-240`). Such a page brings accounts, and its routes move into a scope piped through the new `:members` pipeline, a live route into `live_session :members, on_mount: MyAppWeb.Members`. A signed-out visitor at one is sent to `/sign-in` and, once signed in, back to the page asked for, query kept; an address that is not local sends them home. Sign-in, sign-up and every other page stay open. `LagrangeGen.Plan.members_pages/1` lists the pages, and `LagrangeGen.Accounts.wire/3` writes `lib/my_app_web/members.ex` and the router. A plan with no `access` key generates what it did.
- The generated `test/pages_test.exs` lists `{path, expected}` pairs and asserts each page lands at `expected`: `/sign-in` for a members' page, its own address otherwise (`platform/FR-241`). `LagrangeGen.Base.files/3` computes them from its `plan:` assign, and `LagrangeGen.Accounts.wire/3` marks the members' pages in an existing test.
- `mix lagrange.upgrade` hands the bump off once the pin has moved and `deps.get` has fetched the new ref, when the new ref's task accepts `--handed-off` (`platform/FR-130`): that task runs the upgraders from the old ref, the playbook, the skills, `precommit` and the message, so a fix to the task applies on the bump that takes it. When it fails, the pin, the lock and `deps/lagrange` go back to the old ref. `--json` prints both runs as one document. A bump to a ref whose task lacks the flag runs in one VM as before.
- A generated app's `test`, `precommit` and `prepush` aliases start with `fetch_locked/1`, which runs `mix deps.get` in the alias's env when `mix.lock` names a dependency `deps/` lacks, and nothing otherwise, so a fresh checkout's first `mix test` fetches a package's `only: :test` dependency (`testing/FR-1009`).
- The `restated deps` gate step and `mix lagrange.upgrade`'s pre-check read one package set, `LagrangeGen.RestatedDeps.framework/2`: each dependency the product's `mix.exs` files declare that is a Lagrange package, and each one those declare for the product's build, transitively (`platform/FR-131`). A package's name in a comment no longer adds it, so a product that names `lagrange_admin_kit` only in a comment gets no `phoenix_live_dashboard` finding from the bump; a package without the `lagrange_` prefix, `live_optimistic`, counts on both sides. The upgrader list and the commit message take the same set.
- `mix lagrange.upgrade` moves a dependency the product declares up to the new ref's `mix.lock` version when the product's lock holds a lower one its requirement allows, and keeps a higher one (`platform/FR-108`). For a product with `docker/sandbox-prewarm` it then carries the product lock's newer versions into that prebuilt lock and runs `mix lagrange_gen.prewarm.lock --write` before `mix precommit`, so a shared security bump reaches both locks in one command. The bump that first takes this runs the old task, so check both locks against the new ref's by hand.
- `mix lagrange_gen.prewarm.lock --write --update <package>...` runs `mix deps.update` on those packages before it rewrites the prebuilt lock, so an advisory there has a one-line fix (`testing/FR-938`).
- `mix lagrange.upgrade` gives each `mix.lock` entry of a dependency the product's `mix.exs` files do not declare the new ref's `mix.lock` entry, before `mix deps.update lagrange` and again before `mix deps.get` (`platform/FR-105`). A package dependency moved from hex to git no longer lets its hex children float past Lagrange's versions, as `nimble_options` did to 1.2.0 when `ash_sandbox` moved. The bump that first takes this runs the old task, so check `git diff mix.lock` against the new ref's lock by hand.
- `mix lagrange.upgrade` wraps the body of the commit message it writes at 68 columns, a `- ` bullet continuing two spaces in, and keeps a backticked span or a URL on one line, so a long CHANGELOG line no longer trips a 72-column commit-msg hook (`platform/FR-075`).
- `mix lagrange.upgrade` runs `mix deps.get` after `mix deps.update lagrange`, so a new ref that moves a dependency a package pins (`ex_sandbox`, say) takes the product's `mix.lock` with it before the upgraders run, instead of failing them on a lock outdated (`platform/FR-105`). The bump that first takes this runs the old task, so a moved pin needs `mix deps.get` and `mix lagrange.upgrade <ref> --from <old>` by hand.
- A product's `mix.exs` stops restating the dependencies Lagrange's packages declare (`platform/FR-105`). The gate step `{:"restated deps", LagrangeGen.RestatedDeps.Check}`, which the install and a new app's `.gatehouse.exs` name and the kernel's upgrade adds to `precommit`, fails on a restated pin (`git:`, `github:`, `path:` or `override: true` on either side) and reports a restated hex range. `mix lagrange.upgrade` stops on a restated pin before it moves the pin, writing nothing, and names each line with the same message. The fix is to delete the line, and to add the app to `extra_applications` if the product calls it. The bump that first takes this runs the old task, so a restated pin shows up there as a failed `restated deps` step in `precommit`, or as a divergence before it.
- The generated gates run `LagrangeGen.Encapsulated.Check` as `encapsulated libraries` (`platform/FR-132`): a reference under `lib`, `test` or `config` to a library a package declares in its app env under `lagrange_encapsulates`, today `ExSandbox` and `AshSandbox`, fails `mix precommit` naming the package to call instead. `mix lagrange.upgrade` adds the step to an existing product.
- `mix lagrange.upgrade` runs `mix usage_rules.sync --yes` in `dev` before the gate when `mix.exs` holds a `usage_rules:` config (`platform/FR-075`). The bump that first takes this needs that command by hand, since the task runs from the old pin.
- `mix lagrange_gen.install`'s default `.gatehouse.exs` names its gates and adds `:usage_rules` to both (`verification/FR-990`).
- `mix lagrange.upgrade` fails when the kernel's upgrade left work behind, and names each place.
- Generated applications read `LAGRANGE_*` names and `.lagrange/plan.json`, and old ones keep theirs (`deployment/FR-121`).
- `mix lagrange_gen.prewarm.lock` hands `prewarm-build.sh` its inputs as
  `MIX_EXS_BASE64` and `MIX_LOCK_BASE64`.
- `mix lagrange.upgrade` puts `mix.exs`, `mix.lock` and `deps/lagrange` back
  at the old ref when `deps.update` or an upgrader fails, so a re-run applies
  every step; `--from <ref>` runs the upgraders from a ref other than the pin's.
- `mix lagrange.upgrade` runs `mix lagrange.host.playbook` before the gate
  when the product's `site.yml` is generated (`deployment/FR-095`).
- `mix lagrange_gen.prewarm.lock` runs `lagrange_hosting`'s `prewarm-build.sh`.

- `mix lagrange.install` names its removal date, 2026-12-31.
- `mix lagrange.upgrade <ref>` moves a product's Lagrange pin in one
  command: the `ref:`, `mix deps.update lagrange`, each used package's
  `<package>.upgrade <old> <new>`, `mix precommit`, and a commit message in
  `tmp/lagrange_upgrade_message.txt` with the log and CHANGELOG lines between
  the refs. It never commits; `--dry-run` writes nothing and `--json`
  prints the steps (`platform/FR-075`). `mix deps.update lagrange` fetches
  the ref from the framework checkout, so a ref not yet pushed works; a
  `LAGRANGE_PATH` ref on none of its branches is refused with the command
  that branches it.
- `mix lagrange_gen.install` (formerly `mix lagrange.install`, which still
  runs it) gives a product on Lagrange its agent setup: a
  `usage_rules` configuration that builds the `lagrange-framework` skill
  (and `ash-framework` and `phoenix-framework` for a direct dependency)
  and syncs the `openspec-*` skills, `AGENTS.md` and `CLAUDE.md`, a
  `setup` alias that links the OpenSpec schemas and the git hooks, the
  `precommit`, `prepush` and `openspec.check` aliases those hooks run in
  the `test` environment, the `gatehouse` and `gatehouse_openspec`
  dependencies, a default `.gatehouse.exs` and `/openspec/schemas` in
  `.gitignore`. A second run changes nothing a product configured.

### Breaking

- `lagrange_gen/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Mix.Tasks.LagrangeGen.Prewarm.Lock.lock/3` is internal; run the task.
- The generators' module sources are files under `priv/templates` (`platform/FR-098`), read with `LagrangeGen.Template.read/3`, so these functions are gone. `Accounts.OwnerSources`: `controller/0`, `html/0`, `notices/0`, `passwords/0`, `test/0`; `Accounts.Sources`: `auth_controller/0`, `auth_html/0`, `client_address/0`, `limiter/0`, `secrets/0`, `teams_alone/0`, `token/0`, `user/0`, `who/1`; `Accounts.TeamSources`: `invitation/0`, `invitation_controller/0`, `invitation_html/0`, `member_check/0`, `member_controller/0`, `member_html/0`, `membership/0`, `organization/0`, `organization_controller/0`, `organization_html/0`, `role_check/0`, `teams/0`; `Entitlements`: `entitled/1`, `refusal/0`, `within/1`; `Subscriptions.WebSources`: `billing_controller/0`, `billing_html/0`, `clock_controller/0`, `clock_html/0`, `export_controller/0`, `notice_component/0`, `pricing_controller/0`, `pricing_html/0`, `subscribers_controller/0`, `subscribers_html/0`, `subscribers_test/0`. `LagrangeGen.Subscriptions.Sources` is gone whole, with `charge/0`, `domain/0`, `entitled/0`, `entitlements/0`, `isolation_test/1`, `jobs/0`, `notice/0`, `oban_migration/0`, `payment_method/0`, `plans/0`, `renew/0`, `subscriber_check/0`, `subscription/0`, `subscriptions/1`.
- `LagrangeGen.Plan.path/0` is no longer public. Read the plan with `LagrangeGen.Plan.read/0`, which also finds a plan under its old name.
- `Mix.Tasks.Lagrange.Install.usage_rules/1` is private to
  `Mix.Tasks.LagrangeGen.Install`.
- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeGen.Base.root/0`, `LagrangeGen.Build.form_path/2` and
  `LagrangeGen.router/1`.
