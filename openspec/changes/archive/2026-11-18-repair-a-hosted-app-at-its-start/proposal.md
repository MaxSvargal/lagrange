## Why

On 2026-11-12, hosted tenant applications on staging did not start, for two
causes the platform could have repaired:

- Migrations ran only in a publish's migrate phase. An application whose
  database was behind its code kept failing until it was published again.
- A prebuilt dependency set copied into a workspace before its build had
  finished, or a dependency build left half written, was trusted by Mix's
  manifest. The application failed at compile or start, and nothing
  rebuilt it.

The visitor saw a fault page in both cases.

## What Changes

- An application's start runs its pending migrations before it serves
  when the environment's last deployment went live and no deployment is
  under way (`sandbox/FR-316`). A compile that fails still starts the
  server, as before. A migration that fails does not stop the start: the
  server serves on the database as it was, the output stays in the log,
  and once the application answers, `ApplicationLiveness` writes one start
  record whose `failure_detail` is `migration_failed` and the end of the
  output, credentials redacted, which the owner's site records and the
  agent see. The sandbox is not settled failed. Migrations get 300 s; the
  start does not wait for them. The start's repairs live in
  `Lagrange.Hosting.StartRepair`.
- A start whose compile or launch fails because of a dependency's build
  (`could not compile dependency :x`, `could not find application file:
  x.app`) removes that dependency's builds, says so in the log, and runs
  once more (`sandbox/FR-317`).
- The host's prebuilt set build writes `.complete`, the `cksum` of its
  `mix.lock`, after the set is complete. A workspace copies the set only
  when that marker matches the set's lock and the workspace has no other
  lock, and says so on stderr when it
  does not (`sandbox/FR-318`). The `sandbox_prewarm` role rebuilds a set
  that has no marker.

The requirements are `sandbox/FR-316` to `FR-318`, added to the `hosting`
capability.

## Non-Goals

- A release start (`sandbox/FR-289`) does not rebuild a dependency; it
  falls back to the source start, which does.
- Product images that bake the prebuilt set (Axonn's
  `docker/Dockerfile.sandbox-fullstack`) are product files. Until one
  writes `.complete`, its workspaces compile dependencies cold.
- No new state or field on the sandbox record: `sandbox/FR-304` already
  records an application that does not start, with its log.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex`
- `packages/lagrange_hosting/lib/lagrange/hosting/start_repair.ex`
- `packages/lagrange_hosting/lib/lagrange/hosting/application_liveness.ex`
- `packages/lagrange_hosting/lib/lagrange/hosting/schema.ex`
- `packages/lagrange_hosting/priv/ansible/roles/sandbox_prewarm/`
- Capability: `hosting` (application start).

## Consumers

- Products that host tenant applications (Axonn, Reelsberry): no call
  changes. Cost: a start after a live deployment runs `mix compile` and
  `mix ash.migrate` before the server, both no-ops on an up-to-date
  application. Escape hatch: none needed; the migration runs only after a
  deployment went live.
