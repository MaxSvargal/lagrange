> Superseded in part 2026-11-18 by `record-one-verdict-per-tree`: the recorded-pass rule moves to the one verdict record; the open tasks are not about verdicts and still run.

## Why

The gates disagree about who writes a lock. Axonn's prewarm audit told an agent to run `mix deps.update ecto` in `docker/sandbox-prewarm`; the hand-updated lock dropped the `[:mix]` managers field and then failed `prewarm_lock`, which accepts only `mix lagrange_gen.prewarm.lock --write`. Two pushes and about 40 minutes went to that. The same ecto advisory was fixed three times, once per lock, because the dependency audit reads only the root lock and `apps/` and `packages/`. A push to `main` holds the SSH connection open for the whole ~20 minute `mix prepush`, so it needs hand-set keepalives or dies.

Two gates gave different verdicts on one tree on 2026-11-05. Three tests in `packages/lagrange_model_access/test/lagrange/model_access/guest_roles_test.exs` held the subject key `deployment/FR-202/S2`. The lane's `mix precommit` passed, and prepush's `affected` step failed it 25 minutes in through `package_tests_test.exs`'s `clean!(:overlap)`. And `package_surface` passed one landing and failed the next on the same code, because it reads whatever `tmp/canary` an earlier canary left.

## What Changes

- **A lock has one writer, and every printed fix names it.** The dependency audit's fix for an advisory in the prewarm lock is the prewarm lock writer, which gains `--update <package>`. `mix lagrange.maintain`'s `deps.update` step regenerates the prewarm lock with it.
- **A generated file has one writer too.** A gate step reruns the writer of each generated file a diff touches and fails when its output differs from the committed file, naming the writer. The prebuilt lock's `prewarm_lock` and the codemap's check become rows of one table, and a product registers its own generated files there.
- **One dependency audit over every lock.** `deps.audit` reads every git-tracked `mix.lock`, the prewarm template's included, and names the lock with each finding. Axonn's `mix sandbox.prewarm_audit` becomes redundant.
- **A pin bump carries the platform's versions.** `mix lagrange.upgrade` moves a dependency the product shares with the new ref up to the ref's version when the product's requirement allows it, then regenerates the product's prewarm lock.
- **Cheap checks never wait on each other.** A push gate's static steps need only `compile`; a check over the gate list fails an edge between two static steps. Only test stages wait on the static steps.
- **Precommit gives a package's tests prepush's verdict.** One table holds each package-test check and whether it blocks. The `package_tests` step and the suite that tests the checks read it, and the step runs every check over the packages a diff touches. A duplicated subject key blocks.
- **The surface check reads products at a recorded commit.** `.gatehouse.exs` records a commit per product, the step reads a checkout at that commit, and its verdict names the commit. It no longer reads `tmp/canary`.
- **The hook reads a recorded pass.** `mix prepush` records a pass for the exact commit it ran on with a clean tree; `.githooks/pre-push` accepts a push to `main` whose head holds that record and otherwise names `mix prepush`, running no suite.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: lock writers in printed fixes, a hand edit to any generated file, the audit's lock coverage, static step independence, the push hook's recorded pass, precommit's package-test verdicts (`testing/FR-1021`) and the surface check's product commits (`testing/FR-1022`).
- `platform`: what `mix lagrange.upgrade` carries into a product's locks.

## Impact

- `gatehouse`: `Gatehouse.DepsAudit` (lock list, per-lock fix text), `Gatehouse.Maintain`'s `deps.update` step, `Gatehouse.Gates` (pass record per commit), `mix gates.check` (edge check), `gatehouse.githooks`.
- `lagrange_gen`: `mix lagrange_gen.prewarm.lock` (`--update`), `mix lagrange.upgrade`.
- `.githooks/pre-push`, `docs/agents/gates.md` (the keepalive note goes).
- `ops/lib/gates/runs.ex` (`package_tests/1`), `ops/lib/package_tests.ex`, `Gatehouse.Tests.SuiteChecks` (the overlap verdict), and the promoted `package_tests_test.exs`.
- `Gatehouse.PackageSurface` (`product_roots/2`), `.gatehouse.exs` `package_surface: [products:]`.
- Products: Axonn deletes `apps/axonn/lib/mix/tasks/sandbox.prewarm_audit.ex` and its gate row once its pin carries this change.

## Non-Goals

- Running `mix prepush` remotely. `stop-the-gates-reporting-green` owns the CI workflow.
- Choosing which advisories matter. The audit's verdict and `deps.accepted` stay as they are.
- Moving a product dependency the product pins above the platform's version down to it.
- Ordering the npm or template locks Axonn's audit also reads. They move with Axonn's own change.

## Assumptions

- "Deps updates regenerate the prewarm lock" means the platform's own update paths (`lagrange.maintain`, `lagrange.upgrade`). A bare `mix deps.update` run by hand in the template directory stays possible, and `prewarm_lock` keeps failing it with the writer named.
- The record lives in `_build/prepush.passed`, the ledger prepush already writes, so a fresh clone has no record and its first push runs `mix prepush` by hand.
- The keepalive `core.sshCommand` fallback is needed only if the recorded pass cannot land; it is the last task.

## Consumers

- Axonn: `apps/axonn/lib/mix/tasks/sandbox.prewarm_audit.ex` audits the prewarm lock today and prints `mix deps.update`; `ops/lib/gates.ex` runs it and `prewarm_lock` side by side.
- Reelsberry: its `mix prepush` hook and `deps.audit` step through the same pin.

Cost: a lock-to-writer table in `Gatehouse.DepsAudit`, `--update` on the prewarm lock task, a commit key on prepush's ledger rows, and a hook mode that reads them.
Escape hatch: a product lists its own lock writers in `.gatehouse.exs` `deps_audit: [writers:]`, and `git push --no-verify` stays the documented bypass.
