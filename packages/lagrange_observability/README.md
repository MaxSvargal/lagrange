# lagrange_observability

Telemetry derived from declarations (`observability/FR-001`..`FR-009`): the
event names and catalog, `Lagrange.Observability.metrics/0`, the rollup
reporter, alert rules and objectives, the Ash tracer, the health sweep,
queue depth, step cost and funnel events.

`Lagrange.Observability.Telemetry` is the metric list a dashboard mounts.

The host starts `Lagrange.Observability.Supervisor` and names the engine's
observed side under `config :lagrange_observability, Lagrange.Observability, engine:`. The
tables' migrations are the host's.
