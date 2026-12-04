## Context

See proposal.md, Why. The evidence is from Axonn on 2026-11-19. Commit
`e59fc41b1` changes 14 lock lines: the swoosh, finch, bandit, nimble_pool
and idna bumps, plus the removal of `phoenix_test`,
`phoenix_test_playwright`, `playwright_ex` and `unicode_util_compat`.
`1504eba58` puts the first three back. Axonn's `mix.exs` prefers `test`
for both `precommit` and `fix`. The `deps.unlock` check is a child `mix`
started with no `MIX_ENV` (`packages/gatehouse/lib/gatehouse/steps.ex:436-442`). The fix sets `MIX_ENV`
from the fixer (`packages/gatehouse/lib/gatehouse/gates.ex:1785-1799`). How the check and the fix each
pick an environment depends on how the task was started (`mix fix`, or
`mix gatehouse.fix`, rerun by `in_gate_env/4` at `packages/gatehouse/lib/gatehouse/gates.ex:1734`), so
they could disagree, and in the incident they did.

## Goals / Non-Goals

**Goals:** each of the seven gaps fails at the first command that could
see it: the fix, the commit, the move of `main`, the hook's framework
path, the merge, the template build and the daily advisory scan.

**Non-Goals:** see proposal.md.

## Decisions

1. **A step names the environments it judges in, and its fix inherits
   them.** `%Gatehouse.Step{}` gains `envs:`, defaulting to the gate's
   environment. `subprocess/2` and `fixed?/3` both pass `MIX_ENV`
   explicitly. `deps.unlock` sets `envs: [:dev, :test, :prod]`. Its
   check collects the unused names of each environment and fails on
   their intersection. Its fix becomes `{:run, "mix deps.unlock
   <names>"}`, built from that intersection; it no longer uses
   `--unused`. Alternative: run the fix in `test` only. Rejected: a
   `dev`-only row would then be dropped the same way.
   Enforcement: `testing/FR-1389/S1` over a fixture with a path
   dependency that has a `test`-only dependency.
2. **`mix fix` judges again.** `Gates.fix/2` runs the steps whose fix
   ran a second time, with `changed: :diff`, and raises on any still red.
   This costs one more pass over those steps only. Enforcement:
   `testing/FR-1389/S2`.
3. **Lock completeness is `deps.get --check-locked` per environment.**
   This is Mix's own check that resolution would not change the lock.
   `--only` is not passed, so each run resolves every environment as
   that `MIX_ENV` sees its path dependencies. It runs on a diff touching
   `mix.lock` or a `mix.exs`. Alternative: parse `mix.exs` and compare.
   Rejected: it would restate Mix's resolver.
4. **The base branch guard is a `reference-transaction` hook, not a
   command filter.** Git calls it for every ref update: `merge --ff-only`,
   `reset`, `update-ref`, `push . X:main` and `branch -f`. A PreToolUse
   filter on shell text misses most of these. The hook is POSIX `sh`.
   It reads stdin, returns at once when no line names
   `refs/heads/<base>`, and greps `gatehouse/verdicts.jsonl` under the
   common git directory for the tree's last `precommit` or `prepush`
   row. It starts no `mix`, so a fetch or a commit on a lane pays one
   `read` loop. The actor rule follows `Gatehouse.Events.Context`
   (`packages/gatehouse/lib/gatehouse/events/context.ex:56`):
   `GATEHOUSE_ACTOR`, else `orchestrator` under `CLAUDECODE=1`, else the
   person. The person is never refused, which matches the base-branch rule
   of the `pre-commit` hook (`verification/FR-1003`). Since an actor never
   commits on the base, every agent's move of the base is a merge, a reset
   or the lander. A commit already on `origin/<base>` passed `pre-push`
   when it was pushed, so a pull is not refused.
   Enforcement: `testing/FR-1391` scenarios over a temporary repository
   with the hook installed.
5. **`mix prepush` writes a verdict row as well.** The lander merges
   `--no-ff` and checks that the merge tree equals the graded tree
   (`land/steps.ex:107-131`). A `prepush` verdict on that tree, written
   where `Gates` records the `_build/prepush.passed` row, lets the guard
   pass the lander without reading a per-worktree ledger. The
   cross-worktree lookup of `catch-landing-failures` (`testing/FR-1378`)
   is not needed for this.
6. **No inherited `LAGRANGE_PATH` without a kit file, for a git-pinned
   product.** `kit_export` (`gate-lib.sh:235`) and `CommitGate.kit/1`
   (`commit_gate.ex:291`) unset the variable in that case. `in_gate_env/4`
   applies the same condition: it reruns the task with
   `{"LAGRANGE_PATH", nil}` as it does for `MIX_ENV`. A product that pins
   by `path:` keeps the variable, since there it is the pin. The kit file
   of `verification/FR-1300` stays the one deliberate override. The
   `elixir` plugin is third party and reads `~/.claude/hook-env/`, so the
   consumer removes its export there. Gatehouse's own rerun then covers
   whatever that hook still runs.
7. **Merge steps get a gate of their own and a task to run them.**
   `merge:` in `.gatehouse.exs` lists steps the way `precommit:` does.
   `mix gatehouse.merge` runs them with `GATEHOUSE_MERGE_RANGE`. A row
   that reviews a dropped line is keyed by the merge sha, so it cannot be
   in the merge commit itself, and the task cannot refuse the commit.
   Instead the task exits non-zero until `--check` passes, and the
   hand-back runs the same steps, so a lane cannot finish with the debt.
   Axonn's `merge_check` reads `GATEHOUSE_MERGE_RANGE`, falling back to its
   `origin/main..HEAD` range in `prepush`.
8. **The template build fetches before it builds.** `mix_build/3`
   (`lagrange_test_kit/database.ex:178-200`) runs `mix deps.get` with the same `env` before
   `mix args`. The call runs inside `ensure_template/3`'s advisory lock
   (`lagrange_test_kit/database.ex:866-875`), so two suites never fetch into one `deps/`
   at once. A build runs only when the template is missing, so the fetch
   costs nothing on a warm run.
9. **The preflight repairs version drift.** Its `deps` check
   (`packages/gatehouse/lib/gatehouse/preflight.ex:104-119`) only tests that each directory exists. It now
   compares versions and runs `mix deps.get` on a difference, the way
   `catch-landing-failures`' `testing/FR-1379` repairs assets: the input
   is derived and cheap to make. The comparison reads files, so it stays
   within the 2-second check timeout. The fetch runs after the checks,
   not inside one.
10. **The smallest clearing bump is found by trial.** For each advisory,
   `DepsAudit` copies `mix.exs`, `mix.lock` and `deps/` into a scratch
   directory by APFS or reflink clone, and tries
   `mix deps.update --no-compile` with P alone, then with each parent Q
   (taken from the lock's dependency lists). It keeps the first trial whose
   lock moves P out of the affected range, preferring fewer changed rows.
   `--bump` applies it in the checkout on `advisory/<date>-<package>`.
   The `loop_host` role adds a `lagrange-advisories` timer next to
   `lagrange-green-full`. A day with no new advisory makes no branch,
   since the branch name holds the package and the date.

### Reuse record

- `Gatehouse.Steps.step(:"deps.unlock")` and `subprocess/2`
  (`packages/gatehouse/lib/gatehouse/steps.ex:40`, `:423`): extended with
  environments. No new step module.
- `Gatehouse.Gates.fix/2`, `apply_fixes/2`, `in_gate_env/4`, `gate_env/2`
  (`packages/gatehouse/lib/gatehouse/gates.ex:1701-1806`): the rerun of
  decision 2 and the environment rerun of decision 6.
- `Gatehouse.Verdicts` (`packages/gatehouse/lib/gatehouse/verdicts.ex`):
  the record the ref guard reads; no new store.
- `Gatehouse.Events.Context` actor resolution: reused for the guard's
  actor rule.
- `mix gatehouse.githooks` and `Gatehouse.Githooks.dir/0`: install the
  new hook beside `pre-commit` and `pre-push`.
- `mix gatehouse.land` (`Gatehouse.OpenSpec.Land`): checked. It already
  gates and moves the base. This change makes it the only route for an
  agent and adds no second land command.
- `Gatehouse.Handback` (`packages/gatehouse/lib/gatehouse/handback.ex`):
  runs the merge gate.
- `gate-lib.sh` `kit_path`/`kit_export` and `CommitGate.kit/1`: the kit
  file lookup of `verification/FR-1300`, extended with the git-pin case.
- `Gatehouse.Preflight` deps check: extended. Its gap and `environment:`
  line shapes are kept.
- `LagrangeTestKit.Database.mix_build/3` and `ensure_template/3`'s lock.
- `Gatehouse.DepsAudit` writer lookup (`deps_audit.ex:228`): the parent
  trial feeds the same fix text. `Gatehouse.Maintain`'s branch handling
  (`maintain.ex:44-60`, clean check and `switch -c`) is reused for `--bump`.
- `loop_host` timer templates (`lagrange-green-full.timer.j2`): the
  pattern for the daily timer.
- Axonn `Ops.Gates.Runs.merge_check/2` (`ops/lib/gates/runs.ex:243` in
  Axonn): stays in the product and is listed under `merge:`.

## Risks / Trade-offs

- [Three `deps.unlock` and three `deps.locked` runs cost about 6 s of
  `mix` start-up] → both are diff-scoped to `mix.lock` and `mix.exs`, so
  most commits skip them.
- [`deps.get --check-locked` may reach Hex when the lock is incomplete]
  → that is the failing case. A complete lock with fetched deps resolves
  offline.
- [The ref guard refuses an orchestrator's emergency reset of `main`] →
  `GATEHOUSE_REF_GUARD=off` for that one command, which the refusal names.
- [A verdict record from another machine is absent] → the guard falls
  back to `origin/<base>` ancestry, which the pre-push hook gated.
- [Trial resolutions for the advisory fix take a minute per advisory] →
  they run in the daily job and at `prepush`, never in `precommit`.

## Forward review

### Related changes

- `catch-landing-failures`: shares the preflight, which builds assets
  there and fetches deps here. The two changes touch separate checks.
  Its `testing/FR-1378` sibling pass lookup is independent of the
  verdict row of decision 5.
- `heal-gate-environment`: the Docker reclaim and the upgrade's redirect.
  Independent.
- `align-the-test-template-with-the-products-lock` (approved): builds the
  template against the product's lock rather than `deps/lagrange/mix.lock`.
  Decision 8 makes the directory's `deps/` match whichever lock that is.
  The two compose.
- `keep-main-clean-at-each-landing`, `land-every-lane-through-one-queue`:
  shape the lander. This change only closes the routes around it.

### Options

Two-way door. Every item is a step, a hook, a task or a timer, and is
dropped by removing it. No stored data changes shape: the verdict
record gains `prepush` rows that readers of other gates ignore.

### Load and time budget

Ref guard: under 20 ms on a base move (one `grep` of the verdict file,
one `merge-base`), and one `read` loop otherwise. `deps.locked`: about
3 s on a lock change. The preflight's version compare: under 100 ms for
about 200 packages. The template fetch: about 1 s per template build.
The advisory trials: under a minute per advisory, daily.

### Complexity

Guard O(verdict rows), a linear grep of an append-only file. Advisory
trials O(parents of P). Preflight O(locked packages).

### Resource bounds

The hook exits with git. The daily job is one systemd oneshot per
product, in the existing `lagrange-runs` slice.

### Recursion and re-entry

`mix fix` reruns the steps once and does not fix again. A fix that does
not converge is reported, not retried. The ref guard does not move refs,
so it never triggers itself.
