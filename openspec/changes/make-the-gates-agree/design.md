## Context

See proposal.md, Why. The facts the design rests on, read on `main` at ca0233f7:

- `Gatehouse.DepsAudit.lockfiles/1` lists `:(glob)**/mix.lock` and keeps only the root lock and those under `apps/` and `packages/` (`packages/gatehouse/lib/gatehouse/deps_audit.ex:63`). `docker/sandbox-prewarm/mix.lock` is never read. Its fix text is `mix deps.update <package>` (`deps_audit.ex:194`).
- Axonn's `apps/axonn/lib/mix/tasks/sandbox.prewarm_audit.ex:41` prints "run `mix deps.update <names>` there and rebake". Axonn's `prewarm_lock` step's fix is `mix lagrange_gen.prewarm.lock --write` (`ops/lib/gates.ex`, step `prewarm_lock`).
- `mix lagrange_gen.prewarm.lock` resolves the lock inside the pinned `elixir` image with `prewarm-build.sh`, the way the host does. It takes `--write` and nothing else.
- `Gatehouse.Gates.run/2` already runs static steps side by side and skips only a step whose `needs` failed. Axonn's static steps need only `compile`, and `prewarm_lock` needs nothing. The second failure in the evidence was unaffected on the first push because the lock had not been edited yet; it did not hide behind a halt. FR-939 turns today's shape into a checked property so it cannot regress.
- `.githooks/pre-push` `exec`s `mix prepush` for a push to `main`. `docs/agents/gates.md:147` documents the keepalive `GIT_SSH_COMMAND`.
- `Gatehouse.Gates.run_with_ledger/3` already writes `_build/<gate>.passed` rows keyed by tree hash and step inputs (`gates.ex:425`).

Read at `62429c6f` for D8 and D9:

- Precommit holds a `package_tests` step (`ops/lib/gates.ex:694-700`), so the overlap check does run there. `Runs.package_tests/1` runs `Gatehouse.Tests.SuiteChecks.report/1` only (`ops/lib/gates/runs.ex:218-248`), which covers `:overlap`, `:sync`, `:private`, `:stale` and the ceiling (`suite_checks.ex:13`, `:220-223`). It prints any finding marked `report: true` and fails on the rest (`runs.ex:203-216`).
- An unbaselined duplicate subject key is marked `report: true` (`suite_checks.ex:77-91`), so the step prints it and passes.
- `Ops.PackageTests` adds `:app_refs`, `:vocabulary` and `:sleep` (`ops/lib/package_tests.ex:18`, `:34-42`). The step never runs them.
- The promoted suite's `clean!/1` asserts that a check finds nothing at all, reported findings included (`ops/test/promoted/make_the_framework_tests_open_source_ready/package_tests_test.exs:37-42`). It calls `clean!(:overlap)` at `:54` and `clean!(:vocabulary)` at `:37`. That suite runs in prepush's `affected` step. The ceiling already agrees, since the suite accepts `:over` (`:63-68`).
- `package_surface` reads products from `products: ["tmp/canary/*", "tmp/canary/*/apps/*"]` (`.gatehouse.exs:64`) through `product_roots/2` (`packages/gatehouse/lib/gatehouse/package_surface.ex:1146-1156`), which parses each product's `lib`, `test` and `dev` with no compile. `tmp/canary` is the canary's clone (`ops/lib/canary.ex:4`, `:77`), at whatever product commit the last canary fetched. `packages/lagrange_test_kit/surface.baseline:4` holds `dead LagrangeTestKit.Clock.freeze/1`, which Axonn calls.

## Goals / Non-Goals

**Goals:** one writer per lock, named by every fix; one audit run sees every lock; a pin bump leaves the product's locks no older than the platform's; a push to `main` takes seconds in the hook.

**Non-Goals:** a lock writer for npm lockfiles; any change to which advisories fail.

## Decisions

### D1. A lock-to-writer table in the audit

`Gatehouse.DepsAudit` holds a table: the default writer for a Mix project's lock is `mix deps.update <package>` run in that lock's directory, and `docker/sandbox-prewarm/mix.lock` maps to `mix lagrange_gen.prewarm.lock --write --update <package>`. A product adds rows through `.gatehouse.exs` `deps_audit: [writers: [...]]`. The finding text takes the writer from the row. Alternative: let Axonn's audit change its own message. Rejected: the lock and its writer are the platform's, and the same mistake would recur in the next product with a template.

### D2. `--update` on the writer

`mix lagrange_gen.prewarm.lock --write --update ecto` passes the package list to `prewarm-build.sh` as `mix deps.update <packages>` inside the container before resolving, so the result is the host's resolution with the managers fields intact. Without `--update` the task behaves as today.

### D3. Every tracked lock

`lockfiles/1` drops the `apps`/`packages` filter and keeps any tracked `mix.lock` whose directory holds a `mix.exs`. `deps/` and `_build/` are untracked, so they stay out. The advisory audit runs once per lock directory, as it already does for `apps/`.

### D4. The upgrade carries versions, then rewrites the prebuilt lock

After `deps.update lagrange` and `deps.get`, `mix lagrange.upgrade` reads the new ref's `mix.lock` (it already does for the deps the product does not declare, `forbid-restating-lagrange-deps` 5.1), and for each shared hex package whose product version is lower and allowed by the product's requirement, runs `mix deps.update <packages>`. It then runs the prebuilt lock writer with `--write` when `docker/sandbox-prewarm` exists. Alternative: carry only packages with an open advisory. Rejected: it needs the advisory feed during an upgrade, and the platform's version is the one its tests ran.

### D5. A static step needs only compile

`mix gates.check` (which already reads every gate list to write `docs/agents/gates.md`) fails when a step that is not a test stage lists a `needs` other than `compile`. A test stage is a step whose name the gate module returns from a `test_stages/0` callback, defaulting to steps whose `needs` include every static step.

### D6. The hook reads the pass record

`run_with_ledger/3` already records per-step passes under the tree hash. A prepush that ends with every step passed or earlier, on a clean tree, appends a `prepush<TAB>commit<TAB>tree` row. The hook runs `mix gatehouse.passed prepush <sha>`, which reads only that file and exits 0 or 1 naming `mix prepush`. Alternative: keep running prepush in the hook with a keepalive in `core.sshCommand`. Kept as the fallback only (task 5.1): it still holds a connection for 20 minutes and writes a user's git config.

### D7. One table of generated files

`.gatehouse.exs` gains `generated:`, rows of `{glob, writer}` where the writer is the command that rewrites the file, such as `mix lagrange_gen.prewarm.lock --write` for `docker/sandbox-prewarm/mix.lock` and `mix gatehouse.codemap --write` for `docs/agents/codemap.md`. A new `generated` step in precommit takes the rows whose glob matches a changed path, runs each writer in a scratch copy of the tree, and fails on any byte that differs from the committed file, printing the writer as the fix. The two existing per-file checks become rows and keep their step names as aliases for one release. A writer that needs Docker or the network, as the prebuilt lock's does, is marked `heavy: true` and runs in prepush instead. Alternative: a `# generated by` header in each file. Rejected, because a lock has no comment syntax and a header is prose a hand edit keeps.

### D8. One verdict table for package-test checks

The two gates disagree because two tables decide what blocks. The step follows `report: true` on each finding, and the suite asserts zero findings. One table in `Ops.PackageTests` names each check with `:blocking` or `:reported`, and both read it. A duplicate subject key outside the overlap baseline is `:blocking`, since two tests claiming one scenario leave the scenario index unable to say which proves it. The ceiling stays `:reported` under `testing/FR-059`. The step already scopes to the packages its argv names (`runs.ex:196`), so a diff touching one package checks one package. Alternative: run the promoted suite in precommit. Rejected, since it is tagged `slow` and scans every package (`package_tests_test.exs:13`).

### D9. The surface check owns its product copies

`.gatehouse.exs` `package_surface: [products: [axonn: "<sha>", reelsberry: "<sha>"]]` takes each product's source from `ops/canary.exs` and a commit from this row. The step fetches that commit into `tmp/surface/<product>@<sha>`, reuses the directory when it exists, and prints `products: axonn@<sha>, reelsberry@<sha>` in its verdict. A bump command rewrites one row to the product's `main` head. Alternative: read the product's `main` at `git ls-remote`, as the canary's stamp does. Rejected, because the verdict would still move under unchanged code. Alternative: keep the canary copy and print its commit. Rejected, because a reader would learn the cause after the flake, not avoid it.

### Enforcement

FR-1021 by the `package_tests` step in precommit and its fixture tests; FR-1022 by the `package_surface` step and its fixture products. FR-938 and FR-941 by `Gatehouse.DepsAudit`'s tests over fixture repositories with three locks; FR-939 by `mix gates.check` in precommit; FR-1007 by the `generated` step in precommit and prepush; FR-940 by the hook itself and its tests driving a scratch repository; FR-108 by `lagrange_upgrade_test.exs` against a fixture ref.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.DepsAudit` | Extended: lock list and per-lock writer. |
| Axonn `sandbox.prewarm_audit` | Retired once its pin carries D1 and D3; its OSV client is not needed because `mix deps.audit` already reads the same feed. |
| `mix lagrange_gen.prewarm.lock` | Extended with `--update`. |
| `Gatehouse.Maintain` `deps.update` step | Extended to run the prebuilt writer after `deps.update --all`. |
| `mix lagrange.upgrade` lock carry (`forbid-restating-lagrange-deps` 5.1) | Extended from undeclared deps to shared deps. |
| `Gatehouse.Gates.run_with_ledger/3` ledger | Reused for the pass record; no second file. |
| `mix gates.check` | Extended with the edge check. |
| `gatehouse.githooks` | Installs the hook unchanged; the fallback writes `core.sshCommand` there. |
| `Ops.PackageTests` and `SuiteChecks` | Kept; their checks gain one verdict table. |
| `ops/canary.exs` | Reused for each product's git source. |
| The canary's `tmp/canary` clone | Dropped as an input to `package_surface`. |

## Risks / Trade-offs

- [A product's template lock moves on every upgrade] → That is the point; `prewarm_lock` proves the result, and the upgrade's summary lists each moved package.
- [The recorded pass is local, so a pusher can skip it with `--no-verify`] → Unchanged from today; the remote workflow in `stop-the-gates-reporting-green` is the gate that does not live on a laptop.
- [A recorded product commit goes stale] → The bump is one line, and the canary still builds each product at `main`. A row older than the product's last pin bump is a fair follow-up, not built now.
- [Blocking on duplicate keys fails trees that pass today] → Task 6.1 lists the current duplicates. Each one is fixed or goes into the overlap baseline before the verdict flips.
- [Running the audit per lock costs time] → One `mix deps.audit` per lock directory, a few seconds each; the prebuilt lock adds one.

## Migration Plan

Lands in Lagrange first. Axonn takes it through `mix lagrange.upgrade`, then deletes `sandbox.prewarm_audit` and its step. Rollback is a revert; the old hook still works against a ledger with extra rows.
