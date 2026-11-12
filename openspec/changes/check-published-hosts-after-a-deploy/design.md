## Context

`host-health.sh` already reached the serving node: it finds the slot `current` points at, sources the slot's environment and runs `bin/<product> rpc` through `lagrange-as` as the serving account. The ad-hoc rpc script on the server repeated that by hand.

## Decisions

### D1. The empty prefix is a value, not a missing argument

`argument(:prefix, :string, allow_nil?: false, constraints: [allow_empty?: true, trim?: false])`. The callers that pass a real prefix are unchanged; `""` means every rule, which `like(rule, "%")` already expresses.

### D2. One remote question, then HTTPS from the workstation

The hostnames ride in the health answer the deploy already asks for, so the deploy makes no extra round trip, and a release without the hosting extension answers `null` and is not probed. The requests go from the workstation to `https://HOST/`: that is what a visitor sees, Caddy and certificates included. A `503` carrying `Retry-After` is the starting page and is retried after that many seconds; the "Not published yet" page passes; the "Unavailable" fault page fails at once, since a failed sandbox is not started from the request path; any other 5xx or transport error is retried every 5 s until the wait (120 s) ends, then fails. A host still starting at the end warns: the start's hold already fails the health item when it stays.

### D3. The latest deployment decides

Deployment ids are UUIDv7, so the greatest id per environment is its latest deployment. An environment whose latest deployment failed or rolled back is left out, as it serves no new release.

### D4. The merge check fetches first

`git fetch origin <branch>` runs before `merge-base --is-ancestor`, so a stale remote ref does not refuse a merged HEAD; a failed fetch leaves the last fetched ref. The default branch is `origin/HEAD`, or `main`. A checkout without `origin` is not checked.

### D5. `host.eval` and `host.sites` reuse the slot rpc

`host-eval.sh EXPR` is the tail of the old `host-health.sh`, which now execs it. The code travels as one argument, so it is bounded by the kernel's 128 KiB per argument. `--wake` evaluates, per batch, `Lagrange.Hosting.PublishedHosts.wake/1`, which calls `ColdStartWorker.request/1` for each hostname whose sandbox record is `failed`; a stopped one starts from the request itself. The call lives in `lagrange_hosting` because the host toolkit names no other package's internals (`deployment/FR-276/S2`).
