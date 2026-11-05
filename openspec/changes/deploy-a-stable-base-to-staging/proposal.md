## Why

Once the loop lands changes by itself (`review-and-land-a-finished-change`),
the base moves several times a day with no person at the keyboard, and
the staging host does not follow. A person has to notice that the base
is green, pick a moment when nothing is landing, run `mix host.deploy`
from a clean checkout, and check the result. RESHER's owner asked on
2026-11-05 that the loop do this itself: trunk-based work with `main` as
the only integration branch, and the staging host always running the
latest stable base, so people review the product, not a branch.

The deploy tooling already exists: `mix host.deploy` builds a commit on
the host over SSH and refuses a dirty tree (`deployment/FR-020`), a
failed cutover leaves the previous release serving and a rollback needs
no rebuild (`deployment/FR-026`), and `release.sh activate` refuses a
copy whose content digest differs. What is missing is the rule for when
the base is stable enough to ship, and a record of what shipped.

## What Changes

- **The loop deploys a stable base to staging** (`coding-loop/FR-045`).
  When `loop: [staging: [host:]]` names a host, the watch deploys the
  base head once it is stable: green on `prepush` at that exact commit,
  no red base and no unlanded revert, no landing in progress, at least
  one change landed since the last staging deploy, and no landing within
  the quiet window (`quiet_minutes`, default 30). It runs `mix
  host.deploy --host HOST --json` from a clean scratch worktree at that
  commit, so the release is built once, over SSH only, from exactly the
  graded tree, and then runs the configured smoke commands.
- **A record of what shipped.** A good deploy moves the ref
  `refs/deploy/staging` to the commit and writes an annotated tag
  `staging-YYYY-MM-DD-N` holding the commit, the release's content
  digest, the changes landed since the previous deploy and the smoke
  result. Both are pushed only when `push: true`.
- **A failed deploy rolls back and holds deploys** (`coding-loop/FR-046`).
  A failed cutover already leaves the previous release serving; a
  failure after the cutover or in the smoke runs `mix host.rollback`.
  Either way the loop sets a hold on staging deploys and asks the
  orchestrator one question (`coding-loop/FR-054`); `resume --staging`
  lifts it. Coding goes on.
- **The orchestrator steers, the runner deploys.** The deploy runs by
  rule with no chat open; the orchestrator may call one out of turn
  (`deploy --staging`, skipping only the quiet window) or pause
  staging.
- **Production is a person's promotion of the same artifact.** The tag
  names the digest staging ran; promoting it is a person's act outside
  the loop.

## Non-Goals

- Deploying to production from the loop.
- A second integration branch (`develop`, `staging`): the base is the
  only one, and staging is a ref that follows it.
- New deploy tooling: the loop calls `mix host.deploy`,
  `mix host.rollback` and `mix host.status` as a person would.
- Secrets in the repository: the host inventory and SSH keys stay where
  `ops/host.exs` and the operator's agent already keep them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-045` and `coding-loop/FR-046`.

## Impact

- `packages/lagrange_loop`: the stability rule, the staging deploy step
  in the watch, the hold `staging`, `resume --staging`, the ref and the
  tag; `loop:` key `staging: [host:, quiet_minutes:, smoke:]`.
- `packages/lagrange_host`: `mix host.deploy --json` adds the release's
  content digest to its output.

## Consumers

- RESHER: its staging host follows the base once it sets `staging:
  [host:]`. It integrates on a local `develop` branch while it moves to
  Lagrange; that is transitional, and the loop's base is whatever
  `verification/FR-1003` resolves, so RESHER sets `base:` until it
  integrates on `main`. Cost: one setting. Escape hatch: leave `host:`
  unset.
- axonn, Reelsberry. Cost: none until they adopt the package.
