## Context

`host-health.sh` already reached the serving node: it finds the slot `current` points at, sources the slot's environment and runs `bin/<product> rpc` through `lagrange-as` as the serving account. The ad-hoc rpc script on the server repeated that by hand.

## Decisions

### D1. The empty prefix is a value, not a missing argument

`argument(:prefix, :string, allow_nil?: false, constraints: [allow_empty?: true, trim?: false])`. The callers that pass a real prefix are unchanged; `""` means every rule, which `like(rule, "%")` already expresses.

### D2. One remote question, then HTTPS from the workstation

The hostnames ride in the health answer the deploy already asks for, so the deploy makes no extra round trip, and a release without the hosting extension answers `null` and is not probed. The requests go from the workstation to `https://HOST/`: that is what a visitor sees, Caddy and certificates included. Only 2xx is an answer. A `503` carrying `Retry-After`, or the `Starting…` title, is the starting page and is retried after that many seconds, else 5 s. The "Not published yet" page from a host whose latest deployment is live warns, naming it: the 13 silent hosts were this case, and the product rule records it rather than failing the deploy. The "Unavailable" fault page, a 3xx and a 4xx fail at once; another 5xx and a missing answer are retried every 5 s until the wait (120 s) ends, then fail. A host still starting at the end warns: the start's hold already fails the health item when it stays. The page titles are a contract with `Lagrange.Hosting.Web.ColdStart`; one test reads both sides. The requests run in one `Task.async_stream` of `batch` at once, a wake ahead of each batch's first request, and a request that raises counts as no answer, so a probe error is a failing item and the deploy keeps its exit 3.

### D3. The latest deployment decides

Deployment ids are UUIDv7, so the greatest id per environment is its latest deployment; the query reads only that row per environment (`distinct` on `environment_ref`, sorted by id descending). An environment whose latest deployment failed or rolled back is left out, as it serves no new release.

### D4. The merge check fetches first

`git fetch origin <branch>` runs before `merge-base --is-ancestor`, so a stale remote ref does not refuse a merged HEAD, and a failed fetch refuses. The default branch is `origin/HEAD`, else the one `git ls-remote --symref origin HEAD` names; when neither does, the deploy refuses rather than guessing. A checkout without `origin`, and a dry run, are not checked.

### D5. `host.eval` and `host.sites` reuse the slot rpc, with the code on stdin

`host-eval.sh` is the tail of the old `host-health.sh`, which now execs it. The code travels on standard input end to end: `LagrangeHost.Remote` redirects ssh's stdin from a private temporary file, and the node's rpc expression is a fixed `Code.eval_string(IO.read(:stdio, :eof))`, which reads the caller's stdin through the group leader. No argument list carries the code, so no other account reads it from the process table and no per-argument limit bounds it. `--wake` evaluates, per batch, `Lagrange.Hosting.PublishedHosts.wake/1`, which calls `ColdStartWorker.request/1` for each hostname whose sandbox record is `failed`; a stopped one starts from the request itself. The call lives in `lagrange_hosting` because the host toolkit names no other package's internals (`deployment/FR-276/S2`). The probe calls `Req` directly: `Lagrange.Http` lives in the kernel, which depends on `lagrange_host`, so `ops/seams.exs` lists it as the host package's operator probe.
