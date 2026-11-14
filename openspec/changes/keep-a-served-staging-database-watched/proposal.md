## Why

A served staging can be down for a day with nobody told. On 2026-11-13 a
converge of the loop host dropped and recreated the Postgres cluster. The
row's unit kept running its release, but its database had no tables for 24
hours. The probe of `lagrange-serve` asks only for `/` below 500, and behind
basic auth `/` answers 401 or 308 without touching the database. The converge
that restored the cluster did not rerun the row's migrate. The repair was a
reinstall by hand. Evidence and numbers: `design.md`.

## What Changes

- The serve probe asks a row-configured health path, `serve.health_path`
  (default `/healthz`), directly on the row's port, and only a 200 is green.
  The product's handler touches its database.
- A converge probes each served row that has a release; a red probe reruns the
  current release's migrate as the owner role, restarts the unit, probes
  again and fails the converge if it is still red. Each run is a verdict row.
- A host timer probes every served row every two minutes. A change of state is
  a verdict row (`serve-health`), and the alerting role alerts a red row as a
  critical alert.
- `LagrangeHost.LoopRows.check/1` refuses a `health_path` that is not a path.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: three new requirements beside `deployment/FR-345`, `deployment/FR-346`
  and `deployment/FR-359`, which they build on: `deployment/FR-387` (a serve probe asks
  the database), `deployment/FR-388` (a converge repairs a served database
  without a reinstall), `deployment/FR-389` (a served staging with a broken
  database is a red verdict within minutes).

## Impact

`packages/lagrange_host` (role `loop_host`: `files/lagrange-serve`, `tasks/serve_row.yml`,
a watch unit and timer; role `alerting`: `product-alert`; `LoopRows`;
`usage-rules/hosts.md`). A row whose product answers no 200 on `/healthz` goes
red on its first probe after this lands: set `health_path` to a path that
answers 200, or add the handler (see Open questions in `design.md`).

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve`, whose `answers()` probe every served row runs today: it gains the health path and two modes. The RESHER row (a product repository, outside this tree) is the row that lost its database and needs a `/healthz` handler in its own change.
- `packages/lagrange_host/priv/ansible/roles/alerting/files/product-alert`, which watches the platform's `/health` and units today: it gains the served rows' health states.

Cost: one probe mode and one repair mode in `lagrange-serve`, one timer and unit pair, one alerting observation, three requirements.
Escape hatch: `health_path` names any path the product answers 200; removing the watch timer from the row is one flag (`serve.watch: false`) and the converge probe still runs.

## Metric

Minutes from a served row's database losing its tables to a red `serve-health`
row in the verdict stream and a critical alert: target at most 5, from 1440
(about 24 hours, unnoticed) on 2026-11-13. Read from a Molecule drill that
drops the schema of a served row's database and times the row (`lagrange-verdicts`
timestamps). A second figure: converges that end with a served row red and
nothing said: target 0.
