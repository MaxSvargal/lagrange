## 1. Deploy remote

- [ ] 1.1 Add `deploy_remote` (a remote name, default `"origin"`) to `ops/host.exs` (`LagrangeHost.load/1`, validated like `published_sample`) and check `merged!/2` against it, naming the remote in the refusal. Verify: `cd packages/lagrange_host && mix test test/host_published_test.exs` green with `deployment/FR-312/S1` to `S3`.

## 2. Merge what is live

- [ ] 2.1 In `mix host.deploy`, before the push, read `serving=` from the `release` item of `LagrangeHost.Report.status/4`; when HEAD lacks it, fetch `refs/deployed/<host>` from the deploy remote and `git merge --no-edit` it, aborting and raising on a conflict, raising on an unknown sha, and honouring `--replaces`. The deployed sha is the merge. Verify: `cd packages/lagrange_host && mix test test/host_deploy_serving_test.exs` green with `deployment/FR-1942/S1` to `S4`, using a real bare deploy remote and the host status stubbed through `deps`.
- [ ] 2.2 After a successful cutover push the deployed sha to `refs/deployed/<host>` on the deploy remote (`--force`, since `--replaces` may move it backwards); a failed push is a failing report item. Verify: `cd packages/lagrange_host && mix test test/host_deploy_serving_test.exs` green with `deployment/FR-1943/S1` and `S2`.

## 3. Report live changes trunk lacks

- [ ] 3.1 One function lists `REMOTE/<default>..SERVING`; `mix host.deploy` ends with its `warn` line and `LagrangeHost.Report.status/4` appends a `warn` item `trunk` with merging into `<branch>` as next. Verify: `cd packages/lagrange_host && mix test test/host_deploy_serving_test.exs` green with `deployment/FR-1944/S1`, for both the deploy's last line and `Report.status/4`.

## 4. Products

- [ ] 4.1 Document `deploy_remote` and the hotfix route (one command; the deploy merges what is live; merge the warned commits into trunk afterwards) in the `lagrange_host` guide that describes `mix host.deploy`. Verify: `mix openspec.check` doc references pass.
