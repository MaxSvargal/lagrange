## Why

On 2026-11-12 `mix host.deploy` of Axonn to staging cut over, and its checks said nothing useful. The health item crashed with `argument prefix is required`: `host-health.sh` asks `Lagrange.Observability.firing_alerts!("")` for every firing alert, and Ash casts the empty string to nil. The only sandbox check started one test sandbox, so 13 published hosts that had served 503 for days went unnoticed. The deploy went out from a branch commit `main` lacked. Operating the host then took two ad-hoc shell scripts on the server: one to evaluate Elixir in the serving release with the right environment, one to wake sandboxes in small batches and probe their hosts.

## What Changes

- `observability`: the `:firing` read accepts an empty prefix and returns every firing alert.
- `host-health.sh` adds the published hostnames to its answer: the active hostnames whose environment's latest deployment went live (`Lagrange.Hosting.PublishedHosts`). After the health item `mix host.deploy` requests a sample of them (`published_sample` in `ops/host.exs`, all by default), three at a time, waiting through the starting page; an answer other than 2xx, the starting page or the not-published page fails the deploy after the cutover, naming the host and `mix host.sites`, and the not-published page from a host whose latest deployment is live warns.
- `mix host.deploy` refuses a HEAD that `origin/<default branch>` does not contain, after fetching it, unless `--allow-unmerged`; an unknown default branch or a failed fetch refuses too.
- `mix host.eval FILE.exs` (or `-e EXPR`) evaluates code, sent on stdin, on the serving slot's node through `priv/bin/host-eval.sh`, the slot rpc `host-health.sh` already used, now its own script.
- `mix host.sites [--sample N] [--batch 1..4] [--wait 120] [--wake]` requests the published hosts and reports each one's HTTP status; `--wake` asks the release (`Lagrange.Hosting.PublishedHosts.wake/1`) to start each failed sandbox of a batch before requesting it.

## Non-Goals

- Probing from the host itself: the workstation requests the public hostnames, the path a visitor takes.
- Changing the cold-start pages or worker.

## Capabilities

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-311` to `FR-314`.
- `observability`: ADDED `observability/FR-013`.

## Impact

- `packages/lagrange_observability/lib/lagrange/observability/alert.ex`.
- `packages/lagrange_hosting/lib/lagrange/hosting/published_hosts.ex`.
- `packages/lagrange_host`: `priv/bin/host-eval.sh`, `priv/bin/host-health.sh`, `lib/lagrange_host/published.ex`, `lib/lagrange_host/health.ex`, `lib/lagrange_host.ex`, `lib/lagrange_host/remote.ex`, `lib/mix/tasks/host.{deploy,eval,sites}.ex`.
- `ops/seams.exs`: the probe's `Req` call.
