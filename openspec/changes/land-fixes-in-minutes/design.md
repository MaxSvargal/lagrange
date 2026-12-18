## Evidence

- gate@178, 2026-12-17/18, a RESHER clone: `git push origin HEAD:main` ran the
  `pre-push` hook (`packages/gatehouse/priv/githooks/pre-push`), whose
  `mix gatehouse.passed precommit SHA` (`packages/gatehouse/lib/mix/tasks/gatehouse.passed.ex`)
  found no pass on the new tree; the pusher ran a whole precommit: 30 to 40 minutes
  for a change of one `contract.yaml`.
- `/home/gate/orch/resher-main`: `MIX_ENV=test mix gatehouse.hotfix.land --remote origin --skip-tests`
  cleaned, fetched, merged, compiled and pushed fast-forward in 6 to 7 minutes.
- The same command with no `MIX_ENV` failed at the compile step
  (`packages/gatehouse/lib/gatehouse/hotfix_land.ex`, `step(:compile, ...)`):
  RESHER's `tools/gates/test_lanes.ex` names `LagrangeTestKit.Lanes`, which only
  the test environment compiles. `landing/FR-008/S1` reproduces it with the
  environment switch removed.

## Decisions

- D1. The task switches itself: `Mix.env(:test)` when `MIX_ENV` is unset, and
  every child `mix` gets `MIX_ENV` from `Mix.env()`. A product's
  `preferred_envs` is the product's, so a dependency's task cannot rely on it.
- D2. Tests are off by default for a landing (`--run-tests` or `--tests` turns
  them on); the checks run after the landing, as for `mix lagrange.ship`.
  `--skip-tests` stays accepted, so existing scripts keep working.
- D3. The push keeps `mix gatehouse.openspec.tree_check` (grant 29): the hotfix
  push runs it as a step before its `--no-verify` push, exit 15 when red.
- D4. `mix gatehouse.passed precommit` looks back over at most 50 ancestors
  (`git rev-list --max-count=50`) for a recorded precommit pass. Paths no
  compile or test reads are `openspec/**`, `docs/**` and `*.md`, never under
  `priv/gettext/`. Anything else runs `mix gatehouse.run precommit --since
  ANCESTOR` in a child `mix` (test environment by default), from a checkout
  clean at the commit only, because the steps read the working tree.
- D5. `precommit --since` now scopes by the paths since the ref, as every other
  gate does (`verification/FR-1180`); before, `precommit` ignored it.

## Forward review

### Related changes

`land-on-precommit-and-prove-main-after` (`testing/FR-1190`, `testing/FR-9158`)
made the trunk push read a precommit pass; this change lets that pass come from
an ancestor. `land-without-a-person-or-a-host-script` (`landing/FR-004`) made
the hotfix route read a product's gates module; this one makes it compile there.

### Options

Two-way door: revert the commit. Rejected: running the whole precommit in the
hook (the 30-minute cost), or skipping the precommit check on a push entirely
(an unchecked code change on main).

### Load and time budget

A docs-only push runs no step. A code push runs only the steps its paths since
the ancestor reach. A landing runs no test by default and one tree check.

### Complexity

At most 50 ancestor lookups, each two `git rev-parse` calls and one read of the
verdict record; one `git diff --name-only`.

### Resource bounds

The ancestor walk is capped at 50 commits. The child gate is scoped by paths.

### Recursion and re-entry

The child `mix gatehouse.run precommit` does not push, so the hook is not
re-entered.

### Failure and degraded mode

No passed ancestor, or a checkout not at the commit: the push is refused as
before, naming the command. A red tree check pushes nothing.

### Security and tenancy

No new input reaches a shell: the ancestor sha comes from `git rev-list` and
goes to `System.cmd` as an argument.

### Public interface

`mix gatehouse.hotfix.land --run-tests` is new; exit 15 names a red tree check.
`mix gatehouse.run precommit --since REF` now scopes the precommit.

### Observability

The push prints `precommit: passed on SHA, the pass of ANCESTOR stands: N paths
...` or the steps' own output; the landing prints `tree_check: SHA green`.

### Second and third step

Measure the landing time on the next RESHER hotfix; when it holds under
10 minutes, retire the `--skip-tests` flag.
