## Why

Landing a finished fix on a product's `main` took 30 to 40 minutes
(gate@178, 2026-12-17/18). A plain `git push origin HEAD:main` ran the
`pre-push` hook, whose `mix gatehouse.passed precommit SHA` found no pass on
a new tree and sent the pusher to a whole `mix precommit`, even when the only
change was an OpenSpec `contract.yaml`. See design.md, Evidence, and
`packages/gatehouse/priv/githooks/pre-push`. `MIX_ENV=test mix gatehouse.hotfix.land
--remote origin --skip-tests` did clean, fetch, merge, compile and the
fast-forward push in 6 to 7 minutes, but without `MIX_ENV` it failed with
"Compilation failed due to warnings while using the --warnings-as-errors
option": the product's gate code names a module only its test environment
compiles. Owner grants 20, 29 and 30 (2026-12-18): make the fast route the
default; no push waits on a prepush, and only
`gatehouse.openspec.tree_check` and `openspec.check` stay on a push.

## What Changes

- `mix gatehouse.hotfix.land` runs in the `test` environment unless `MIX_ENV`
  names another, runs no test unless `--run-tests` or `--tests` asks, and runs
  `mix gatehouse.openspec.tree_check` on the head before its fast-forward push
  (`landing/FR-008`).
- `mix gatehouse.passed precommit`, which the trunk `pre-push` reads, never asks
  for a whole precommit: a passed tree stands; the pass of the newest passed
  ancestor stands when only paths no compile or test reads changed since it;
  otherwise only the steps whose inputs changed since that ancestor run, through
  `mix gatehouse.run precommit --since ANCESTOR`, which now scopes `precommit`
  too (`testing/FR-9182`).
- The orchestrator skill names `mix gatehouse.hotfix.land` (or `mix
  lagrange.ship`) as the one route of a fix, never a plain push.

## Capabilities

### Modified Capabilities

- `landing` adds the default environment, test choice and tree check of the hotfix landing.
- `testing` adds the trunk push's reuse of a passed ancestor.

## Impact

`gatehouse` only: `Gatehouse.HotfixLand`, `mix gatehouse.hotfix.land`, `mix
gatehouse.passed`, `Gatehouse.Gates` (precommit `--since`) and the `pre-push`
hook's comment; the orchestrator skill text in `gatehouse_openspec`. A landing
that wants tests now passes `--run-tests`; `--skip-tests` is still accepted.
A new exit status 15 names a red tree check.
