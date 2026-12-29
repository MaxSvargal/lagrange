## D1: the probe is a behaviour with one callback

`app_down?(run) :: boolean`, read from `config :lagrange_engine,
Lagrange.Engine.Pipeline, continuation_probe: Module`. A probe that
raises or returns anything else counts as "not down": a failed
measurement must not end a stage the old way would have continued.

## D2: the delay

`continuation_delay_ms` (default 0, so nothing changes until a product
sets it) doubled per spent continuation, capped by
`continuation_delay_cap_ms`.
