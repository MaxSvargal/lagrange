## 1. Sampler

- [x] 1.1 Add `Lagrange.Tracing.Sampler` (`:otel_sampler`): drop a fast, unfailed, parentless query span; the `:transaction` and `:all` tiers; delegate the rest to `parent_based(always_on)`. Verify: `contract/sampler_test.exs` S1 and S2 pass.
  Fault-injection: packages/lagrange_engine/lib/lagrange/tracing/sampler.ex -- `when total < slow_us` became `when total <= slow_us * 10`
  Caught-by: openspec/changes/reduce-idle-trace-volume/contract/sampler_test.exs -- "a slow, or failed, query span with no parent is kept"
  Result: the same edit also failed "the threshold is the sampler's option" and "all drops every fast query under a parent, and keeps a slow one". Deleting the `error.type` guard failed "a slow, or failed, query span with no parent is kept" alone.
  Decision: default tier is `:parentless`; child queries stay so a request's trace still shows its queries (design D2). Threshold default 10 ms.
- [x] 1.2 Tag a failed query with `error.type` and a `begin`/`commit` with `db.operation.name` before the span is sampled, by wrapping `OpentelemetryEcto.handle_event/4` under its handler id. Verify: S1's handler test passes.
  Fault-injection: packages/lagrange_engine/lib/lagrange/tracing.ex -- the `"error.type"` key became `"error.kind"`
  Caught-by: openspec/changes/reduce-idle-trace-volume/contract/sampler_test.exs -- "a failed query carries error.type, and a begin carries its operation"

## 2. Periodic job roots

- [x] 2.1 Read each Oban instance's crontab from `[:oban, :supervisor, :init]` into the sampler's periodic set (sub-hourly entries only), and keep such a root for one trace id in `periodic_rate` (default 20), carrying `SampleRate`. Verify: S3 passes.
  Fault-injection: packages/lagrange_engine/lib/lagrange/tracing/sampler.ex -- `MapSet.size(minutes) > 1` became `>= 1`
  Caught-by: openspec/changes/reduce-idle-trace-volume/contract/sampler_test.exs -- "a quarter-hourly root is sampled; a daily one, or any other job, is kept"
  Result: removing `root?(parent)` from `periodic_root?/2` failed "a periodic worker's job under a parent follows the parent". 2000 random trace ids keep about 100.
  Decision: the gateway heartbeat (every 15 s, its own root, also on the every-minute crontab) is covered by this set; no product code changes (R3).
- [x] 2.2 Carry `SampleRate` to a kept root's children through tracestate, and let `SampleRate` through `Lagrange.Tracing.Egress`. Verify: S4 passes.
  Fault-injection: packages/lagrange_engine/lib/lagrange/tracing/sampler.ex -- the fallback returned `extra` without `inherited_rate(tracestate)`
  Caught-by: openspec/changes/reduce-idle-trace-volume/contract/sampler_test.exs -- "a kept periodic root's children carry its SampleRate; a dropped root's are dropped"
  Result: renaming the allow-list entry to `"SampleRateX"` failed "a kept periodic root leaves the node through Egress carrying SampleRate".

## 3. Product wiring

- [x] 3.1 Write the product's `sampler:` and `host.name` config lines into design D6. Verify: the lines name only modules this change adds.
  {no-behavior: design text only; the product applies the lines after this branch merges}
  Decision: no product edit here; the product's coordinator applies D6. `service.instance.id` already comes from the SDK.
