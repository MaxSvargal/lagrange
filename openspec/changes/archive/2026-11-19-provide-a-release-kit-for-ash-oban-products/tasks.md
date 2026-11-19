## 1. The release kit

- [x] 1.1 Write `deployment/FR-390/S1` to `S4` first in `packages/lagrange_app/test/lagrange_app/release_start_test.exs` over a fixture product with an AshOban cron; red while no `start_offline/2` exists. Then add `LagrangeApp.Release.start_offline/2` (design D1). Verify S1 to S4. Oracle: setting `plugins: false` fails S1 with the cron error; starting the endpoint server fails S3.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/release.ex -- the Oban override `[testing: :manual]` replaced by `[plugins: false]`
  Caught-by: packages/lagrange_app/test/lagrange_app/release_start_test.exs:32 -- S1 fails with "Must configure cron" (S2, S3, S4 too)
  Fault-injection: packages/lagrange_app/lib/lagrange_app/release.ex -- the endpoint override `[server: false]` replaced by `[]`
  Caught-by: packages/lagrange_app/test/lagrange_app/release_start_test.exs:58 -- S3 fails: the fixture endpoint stops with `:eaddrinuse`
- [x] 1.2 Write `deployment/FR-391/S1` to `S3` first in `packages/lagrange_app/test/lagrange_app/release_pending_test.exs` with a role that has no create right. Then add `pending_migrations/1` (D2). Verify S1 to S3. Oracle: calling `Ecto.Migrator.migrations/1` fails S1 and S3, which assert no table is created.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/release.ex -- the applied set read from `Ecto.Migrator.migrations(repo, paths)` instead of one `select`
  Caught-by: packages/lagrange_app/test/lagrange_app/release_pending_test.exs:52 -- S1 fails: `permission denied for schema public` for the role with no create right
  Caught-by: packages/lagrange_app/test/lagrange_app/release_pending_test.exs:71 -- S3 fails: `tables(url) == 0` is 1, the count created `schema_migrations`
- [x] 1.3 Write `deployment/FR-392/S1` to `S4` first in `packages/lagrange_app/test/lagrange_app/health_test.exs`. Then add `LagrangeApp.Health.check/1` and the `Plug` (D3). Verify S1 to S4 and `mix gatehouse.api` (snapshot of `lagrange_app` rewritten with `mix gatehouse.api --write lagrange_app`). Oracle: answering 200 on `select 1` alone fails S2.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/health.ex -- the pending count skipped, 200 on `SELECT 1` alone
  Caught-by: packages/lagrange_app/test/lagrange_app/health_test.exs:51 -- S2 fails: `{200, %{status: "ok"}}` for the empty database
  Caught-by: packages/lagrange_app/test/lagrange_app/health_test.exs:83 -- S4 fails: `{200, %{status: "ok"}}` where the count cannot read its versions

## 2. The gates

- [x] 2.1 Write `testing/FR-1286/S1` to `S4` first in `packages/gatehouse/test/gatehouse/alias_check_test.exs` over fixture `mix.exs` files. Then add `mix gatehouse.alias.check`, the `precommit` step and the pre-push message (D4). Verify S1 to S4. Oracle: accepting a record in the middle of the alias fails S3.
  Fault-injection: packages/gatehouse/lib/gatehouse/alias_check.ex -- an alias list counted as recorded when any element, not the last, is `gatehouse.passed.record GATE`
  Caught-by: packages/gatehouse/test/gatehouse/alias_check_test.exs:73 -- S3 fails: the task returns instead of exiting `{:shutdown, 1}`
- [x] 2.2 Write `verification/FR-1277/S1` to `S5` first in `packages/gatehouse/test/gatehouse/ceiling_raise_test.exs` over a fixture repository with a detached checkout. Then add `mix gatehouse.ceiling.raise`, `Gatehouse.Ceilings.raises/2` and the readonly exemption (D5). Verify S1 to S5. Oracle: judging by branch name fails S1; trusting the trailer alone fails S3; ignoring the file list fails S4.
  Fault-injection: packages/gatehouse/lib/gatehouse/ceilings.ex -- the raise commits read only when `git symbolic-ref HEAD` names a branch
  Caught-by: packages/gatehouse/test/gatehouse/ceiling_raise_test.exs:57 -- S1 fails: the detached checkout reports "rose from 10 to 12 with no person's raise commit"
  Fault-injection: packages/gatehouse/lib/gatehouse/ceilings.ex -- a commit with a `Ceiling-Raise:` trailer counted as allowed whoever authored it
  Caught-by: packages/gatehouse/test/gatehouse/ceiling_raise_test.exs:78 -- S3 fails: the agent's hand edit gives no finding
  Fault-injection: packages/gatehouse/lib/gatehouse/ceilings.ex -- the commit's file list ignored: no `files == [path]` condition and no widened finding
  Caught-by: packages/gatehouse/test/gatehouse/ceiling_raise_test.exs:113 -- S4 fails: no finding names `lib/a.ex` beside the ceiling file

## 3. Product adoption note

- [x] 3.1 Add the kit, the alias check and the ceiling path to `docs/agents/gates.md` and the `lagrange_app` usage rules, with the RESHER line counts. Verify the docs check passes. {no-behavior: documentation}

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate provide-a-release-kit-for-ash-oban-products --strict`. Verify precommit and validate exit 0 and the check names nothing from this change (SCR-001). {no-behavior: gate runs; no logic}
