## Why

A host serves one commit, `deployed/current`. A deploy replaces it with the commit it sends, and nothing checks that the
new commit contains the old one. On 2026-12-03 Axonn production lost a fix this way:

1. 09:58Z: an orchestrator deployed `8959ef4b9` from an unmerged hotfix branch with `--allow-unmerged`.
2. 10:19Z: another session deployed main `ecff3e208` with `--allow-unmerged`. Main lacked the hotfix, so the fix left
   production without a word.
3. 11:16Z: the first orchestrator redeployed `032cecf18`, main plus the hotfix. That commit was on no branch of the CI
   mirror either, so the next main deploy would drop it again.

`deployment/FR-312` was meant to stop this. `merged!/2` (`packages/lagrange_host/lib/mix/tasks/host.deploy.ex:240`)
checks `origin`'s default branch. For Axonn that is GitHub, which lags the CI mirror by hundreds of commits. Every
deploy passes `--allow-unmerged`, and the flag turns the only check off.

Hotfixes must stay fast: one command, no waiting on checks. The operator asked (2026-12-03, translated): "Fix it so
everything works correctly with hotfixes too; let the platform or the orchestrator merge everything properly before a
hotfix."

## What Changes

- **A deploy merges what is live.** Before any push, `mix host.deploy` reads the serving commit from the `release` item
  that `LagrangeHost.Report.status/4` already reads (`serving=<sha>`). When HEAD lacks it, the task fetches it from the
  deploy remote's `refs/deployed/<host>`, merges it into HEAD, deploys the merge and names the merged commits.
  - A conflict aborts the merge, leaves the checkout as it was, and refuses, naming the files and the serving commit.
  - A serving commit that cannot be fetched is refused, named as unknown.
  - `--replaces SHA` naming the serving commit deploys HEAD without it; any other value is refused.
  - A host serving nothing and `--dry-run` are not checked. `--allow-unmerged` does not skip this step.
- **A deploy publishes what is live.** After a cutover succeeds, `mix host.deploy` pushes the deployed commit to
  `refs/deployed/<host>` on the deploy remote. The next deployer can then always fetch it, whoever deployed it.
- **Live but not on trunk is visible.** `mix host.deploy` ends with a warning naming the live commits the deploy
  remote's default branch lacks, and `mix host.status` reports the same as a `warn` item. The next orchestrator to read
  status merges the hotfix into trunk.
- **The merged check reads the real trunk.** `merged!/2` checks against the remote named by `deploy_remote` in
  `ops/host.exs`, `origin` by default. A product whose trunk lives on a CI mirror then checks against that mirror and
  stops needing `--allow-unmerged` for ordinary deploys.
- No shell is added. Every deploy path already runs `mix host.deploy`: by hand, the staging steward
  (`mix gatehouse.land.deploy_host`), and the loop host's `lagrange-deploy`.

## Non-Goals

- Merging the hotfix into trunk automatically: trunk keeps its gates, and the warning hands the merge to the
  orchestrator.
- A lock between deployers: the host's deploy lock already serialises cutovers, and each deploy now contains the one
  before it.

## Impact

- `packages/lagrange_host/lib/mix/tasks/host.deploy.ex`, `packages/lagrange_host/lib/lagrange_host.ex` (the
  `deploy_remote` key), `packages/lagrange_host/lib/lagrange_host/report.ex`, and the tests of each.
- Spec `deployment`: new `FR-1942` to `FR-1944`; `FR-312` modified.
- Products pick it up on their next pin; Axonn sets `deploy_remote: "ci"`. Nothing on the host changes.
