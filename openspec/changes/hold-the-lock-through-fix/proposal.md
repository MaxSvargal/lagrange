## Why

Clearing one advisory in Axonn on 2026-11-19 (Axonn `e59fc41b1`, repaired
by `1504eba58`) broke the product's test lock, put it on local `main`, and
cost a 50-minute `prepush`. Each step was a gap in the gate tooling, not
in the bump:

- **`mix fix` dropped three locked dependencies.** `e59fc41b1` bumps
  swoosh 1.28 to 1.30 and also removes `phoenix_test`,
  `phoenix_test_playwright` and `playwright_ex`, which
  `packages/lagrange_test_kit_web/mix.exs:76` declares `only: :test`. The
  `deps.unlock` step judges with a child `mix` that is given no
  `MIX_ENV` (`packages/gatehouse/lib/gatehouse/steps.ex:449`), while its
  fix runs under the fixer's `Mix.env()`
  (`packages/gatehouse/lib/gatehouse/gates.ex:1828`), and the fix,
  `mix deps.unlock --unused` (`packages/gatehouse/lib/gatehouse/steps.ex:47`), unlocks whatever one
  environment does not load. `Gates.fix/2` (`packages/gatehouse/lib/gatehouse/gates.ex:1726`) then reports
  success without running the step again.
- **No step checks that the lock is complete.** `deps.unlock` refuses an
  extra row; nothing refuses a missing one, so the lock without the
  three rows passed `precommit`.
- **The red run reached local `main` anyway.** The session piped
  `mix precommit` through `| tail`, lost the exit status, and moved `main`
  with `git merge --ff-only`. `mix gatehouse.land` gates a landing
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:175`),
  but nothing stops a move of the base branch that bypasses it; the
  pre-push hook (`packages/gatehouse/priv/githooks/pre-push`) only guards
  the push.
- **The commit hook built a stale framework.** The hook's `mix` read a
  `LAGRANGE_PATH` the session inherited instead of the product's pin. The
  gatehouse hooks export the checkout's kit file when there is one and
  otherwise keep the inherited value
  (`packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-lib.sh:232`,
  `packages/gatehouse/lib/gatehouse/commit_gate.ex:291`).
- **A merge's dropped-line rows were written hours later by another
  session.** Axonn's `merge_check` step (`verification/FR-095`) runs only in
  `prepush`, so the session that resolved the merge never saw it.
- **A shared checkout with stale deps failed six suites.** Its `deps/`
  held swoosh 1.28 while its `mix.lock` said 1.30; the test-template build
  (`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:178`,
  `mix_build/3`) ran `mix` there and stopped on "Unchecked dependencies
  ... lock mismatch". The preflight checks only that each locked package's
  directory exists (`packages/gatehouse/lib/gatehouse/preflight.ex:104`).
- **The advisory fix named the wrong package.** The `deps.audit` step
  names `mix deps.update idna` (`packages/gatehouse/lib/gatehouse/deps_audit.ex:9`),
  which cannot move idna while swoosh 1.28 constrains it; the clearing
  bump of the parent was found by hand.

## What Changes

- A step's check and its fix run in the same environments. `deps.unlock`
  judges in `dev`, `test` and `prod` and unlocks only rows that every one
  of them leaves unused. `mix fix` runs each fixed step again and fails
  naming any step still red.
- A new `deps.locked` precommit step fails when `mix deps.get
  --check-locked` would change `mix.lock` in `dev`, `test` or `prod`.
- A `reference-transaction` hook refuses an agent's move of the base
  branch to a commit whose tree has no green `precommit` or `prepush`
  verdict, unless the commit is already on `origin/<base>`. `mix prepush`
  records its pass in the verdict record, so the lander's move passes.
- The gatehouse hooks and the gate tasks resolve the framework from the
  checkout's kit file, else the pin. An inherited `LAGRANGE_PATH` is
  dropped, and one line names it.
- `mix gatehouse.merge REF` merges and runs the project's `merge` gate
  steps over the commits it made. It exits non-zero until they pass, and
  `mix gatehouse.handback` refuses a branch whose merges fail those steps.
- `mix_build/3` runs `mix deps.get` in its directory and environment
  before the build. The preflight repairs a `deps/` whose versions differ
  from `mix.lock`.
- The advisory fix names the smallest in-range bump that clears the
  advisory: the package alone, else the package with the parent that
  constrains it. `mix gatehouse.deps_audit --bump` makes that bump on a
  local `advisory/` branch through the commit gate, and a loop host runs
  it daily.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `testing/FR-1389` fixes run in the check's environments and are
  re-judged; `testing/FR-1390` the lock is complete for every
  environment; `testing/FR-1391` the base branch moves only to a green
  tree; `testing/FR-1392` hooks resolve the framework from the kit file
  or the pin; `testing/FR-1393` the merging session runs the merge steps;
  `testing/FR-1395` the preflight repairs deps that differ from the lock;
  `testing/FR-1396` the advisory fix is the smallest clearing bump.
- `test-kit`: `testing/FR-1394` the template build syncs deps first.

## Non-Goals

- A lint or an `await_page` form for browser tests that wait on one thing
  and assert another (`8dfcddec6` in Axonn). `await_page/4` is Axonn's own
  helper (`browser_case.ex` line 382 in Axonn's `axonn_web` test support); Lagrange ships
  no browser wait, and a product adds such a rule to its own hygiene rows
  (`testing/FR-053`, `source_rules: [hygiene: [rows: ...]]`). It belongs in
  an Axonn change.
- Moving Axonn's `merge_check` into gatehouse. This change gives a
  product's merge steps a place to run (`merge:` in `.gatehouse.exs`);
  the check stays the product's.
- The third-party `elixir` plugin's commit hook and the per-machine file
  it sources (`~/.claude/hook-env/<repo>.env`). Lagrange does not ship
  them. The product drops its export there (see Consumers).
- Detecting `| tail` and other pipes that hide an exit status. The base
  branch guard makes a lost status harmless; matching shell text would
  not.
- Pushing or opening a merge request for an advisory branch. The branch
  stays local, as `mix lagrange.maintain`'s does (`testing/FR-302`).
- Anything in `catch-landing-failures` or `heal-gate-environment`: the
  framework pin on `main`, the pass shared across worktrees, the asset
  preflight, the capacity status, the Docker reclaim and the upgrade's
  pushed-ref check.

## Impact

- `packages/gatehouse`: `Gatehouse.Steps` (`deps.unlock`, new
  `deps.locked`), `Gatehouse.Gates` (`fix/2`, `apply_fixes/2`,
  `in_gate_env/4`, the prepush pass record), `Gatehouse.CommitGate`,
  `Gatehouse.Preflight`, `Gatehouse.DepsAudit`, `Gatehouse.Handback`, a new
  `mix gatehouse.merge` task, and a new `reference-transaction` hook in
  `priv/githooks`.
- `packages/gatehouse_openspec`: `gate-lib.sh` and `session-start.sh` of the
  Claude plugin.
- `packages/lagrange_test_kit`: `LagrangeTestKit.Database.mix_build/3`.
- `packages/lagrange_host`: a daily advisory timer in the `loop_host` role.

## Consumers

- Axonn: `mix.exs` resolves Lagrange from `LAGRANGE_PATH` or `deps/lagrange`
  and runs `fix` and `precommit` in `test`. `ops/lib/gates/runs.ex` holds
  `merge_check`, which moves into `.gatehouse.exs` `merge:`.
  `apps/axonn/test/mix_tasks/axonn.test.container.ex` calls `mix_build/3`.
  Cost: one cheap step, the merge step listed twice, the export line
  removed from `~/.claude/hook-env/axonn-elixir.env`.
  Escape hatch: drop `deps.locked` from `.gatehouse.exs`; a person moves
  `main` as before, and `GATEHOUSE_REF_GUARD=off` lifts the guard for one
  command.
- Reelsberry: pins Lagrange the same way and runs the same `precommit`,
  hooks and test template. It gets every item with the next pin bump and
  `mix gatehouse.githooks`.
  Cost: none beyond the bump. Escape hatch: the same as Axonn's.
