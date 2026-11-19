# lagrange_observability usage rules

Telemetry derived from declarations: the event catalog, the metric list,
rollups, alert rules and objectives, the Ash tracer, the health sweep and
funnel events.

- Start `Lagrange.Observability.Supervisor` in the host's tree and name the
  engine's observed side under
  `config :lagrange_observability, Lagrange.Observability, engine:`.
- Wrap work in a span with `Lagrange.Observability.span/3`; never emit a
  `:telemetry` event whose name no declaration owns.
  `Lagrange.Observability.check_names/1` reports one.
- Hand `Lagrange.Observability.metrics/0` to the reporter; never build
  `Telemetry.Metrics` by hand for a declared event.
- Mount `live_dashboard "/dashboard", metrics: Lagrange.Observability.Telemetry`;
  `Telemetry.metrics/0` adds Phoenix, the VM and the repo, and it starts nothing. A module in
  `config :lagrange_observability, :telemetry_modules` adds its own with
  `metrics/0`, each naming an event of its `events/0`.
- Declare an objective on the resource or flow; the alert rules come from
  `Lagrange.Observability.alert_rules/0`. Read them with `alerts/1`,
  `objectives/1` and `health/1`.
- Read a source's metric for a chart with
  `Lagrange.Observability.series/4`; it picks raw, minute or hour rows and
  answers at most 2,000 points with the resolution it used.
- Subscribe to `Lagrange.Observability.Live.source_topic/1` and
  `state_topic/1` for kept batches and state changes.
- The tables' migrations are the host's.
