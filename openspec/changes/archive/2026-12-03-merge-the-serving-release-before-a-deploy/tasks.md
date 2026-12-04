## 1. Deploy remote

- [x] 1.1 Add `deploy_remote` (a remote name, default `"origin"`) to `ops/host.exs` (`LagrangeHost.load/1`, validated like `published_sample`) and check `merged!/2` against it, naming the remote in the refusal. Verify: `cd packages/lagrange_host && mix test test/host_published_test.exs` green with `deployment/FR-312/S1` to `S3`.
  - Result: `host_published_test.exs` 26 passed, `deployment/FR-312/S1` to `S3` among them (S3: `deploy_remote: "ci"` deploys a HEAD on `ci/main`, unset it is refused naming `origin/main`; a non-name `deploy_remote` is refused by `load/1`).
  - Fault-injection: `live!/6` checks `"origin"` instead of `config.deploy_remote` / Caught-by: `deployment/FR-312/S3` "deploy_remote names the remote whose default branch is checked".

## 2. Merge what is live

- [x] 2.1 In `mix host.deploy`, before the push, read `serving=` from the `release` item of `LagrangeHost.Report.status/4`; when HEAD lacks it, fetch `refs/deployed/<host>` from the deploy remote and `git merge --no-edit` it, aborting and raising on a conflict, raising on an unknown sha, and honouring `--replaces`. The deployed sha is the merge. Verify: `cd packages/lagrange_host && mix test test/host_deploy_serving_test.exs` green with `deployment/FR-1942/S1` to `S4`, using a real bare deploy remote and the host status stubbed through `deps`.
  - Result: `host_deploy_serving_test.exs` 13 passed, `deployment/FR-1942/S1` to `S4` among them. The merged check excludes the serving commit, so a trunk HEAD merged with a live hotfix deploys without `--allow-unmerged`; it runs after the fetch and before the merge, so a refusal leaves the checkout as it was.
  - Fault-injection: never merging (S1 x2, S2, FR-1943/S1, FR-1944/S1 fail); no `merge --abort` (S2 fails); `--replaces` accepting any sha (S4 fails); `--allow-unmerged` skipping the step (S1 flag test, S2 fail) / Caught-by: the tests named.
- [x] 2.2 After a successful cutover push the deployed sha to `refs/deployed/<host>` on the deploy remote (`--force`, since `--replaces` may move it backwards); a failed push is a failing report item. Verify: `cd packages/lagrange_host && mix test test/host_deploy_serving_test.exs` green with `deployment/FR-1943/S1` and `S2`.
  - Result: `host_deploy_serving_test.exs` green with `deployment/FR-1943/S1` (ref names the merge, a fresh clone fetches it; `--replaces` replaces the ref) and `S2` (a `pre-receive` refusal fails `deployed`, exit 3, the cutover stays).
  - Fault-injection: no publish (3 FR-1943 tests fail); push without `--force` (S4 and the FR-1943 `--replaces` test fail) / Caught-by: those tests.

## 3. Report live changes trunk lacks

- [x] 3.1 One function lists `REMOTE/<default>..SERVING`; `mix host.deploy` ends with its `warn` line and `LagrangeHost.Report.status/4` appends a `warn` item `trunk` with merging into `<branch>` as next. Verify: `cd packages/lagrange_host && mix test test/host_deploy_serving_test.exs` green with `deployment/FR-1944/S1`, for both the deploy's last line and `Report.status/4`.
  - Result: `LagrangeHost.Trunk.lacking/4` lists `REMOTE/<default>..SERVING`; `host_deploy_serving_test.exs` green with `deployment/FR-1944/S1` for the deploy's last line and for `Report.status/4`; a checkout without the remote gets no item.
  - Fault-injection: the deploy's trunk item dropped; `Report.status/4`'s trunk item dropped / Caught-by: the two FR-1944/S1 tests, one each.

## 4. Products

- [x] 4.1 Document `deploy_remote` and the hotfix route (one command; the deploy merges what is live; merge the warned commits into trunk afterwards) in the `lagrange_host` guide that describes `mix host.deploy`. Verify: `mix openspec.check` doc references pass.
  - Result: `packages/lagrange_host/README.md`, `mix host.deploy`, documents `deploy_remote`, the merge of the serving commit, `refs/deployed/<host>`, `--replaces` and the hotfix route; CHANGELOG entry added. `mix openspec.check`: `docs.rules` ok; its failures are the pending approval (status draft, no contract, unreserved FR-1942 to FR-1944, `level: behavior`) and three other changes' dependency edges.
