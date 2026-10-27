# axonn_observability

Telemetry derived from declarations (`observability/FR-001`..`FR-009`): the
event names and catalog, `Axonn.Observability.metrics/0`, the rollup
reporter, alert rules and objectives, the Ash tracer, the health sweep,
queue depth, step cost and funnel events.

The host starts `Axonn.Observability.Supervisor` and names the engine's
observed side under `config :axonn_observability, Axonn.Observability, engine:`. The
tables' migrations are the host's.
