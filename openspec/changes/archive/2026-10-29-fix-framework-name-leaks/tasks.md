## 1. Fixes

- [x] 1.1 Guard and CLI driver messages name the config keys they read. Verify: the guard test asserts the message names `Lagrange.Storage.Filesystem, root:`; `git grep -n AXONN_ -- packages/lagrange_engine/lib/lagrange/engine/roles packages/lagrange_model_access/lib/lagrange/model_access/cli` names only `guard.ex:10` and `cli/stream.ex` (the `AXONN_INTEGRATION_CLI` test switch, renamed by `own-names-by-their-reader`).
  - Decided 2026-10-29: the driver hint drops the product's "an unset variable means cli" clause along with the env var; it names only the config key and the module to put there.
- [x] 1.2 Add the `:artifact_recorded` clause to `outward/1`. Verify: a test keyed `webhooks/FR-002` delivers `artifact.recorded`; oracle: the delivered type and data.
  - Decided 2026-10-29: the test publishes through `EventCatalogue.publish/1` to a configured sink, the seam the webhook sink plugs into; no Lagrange test wires a webhook sink end to end yet.
- [x] 1.3 Delete the eight stale rows. Verify: `mix gatehouse.surface` reports no `Axonn.` row. {no-behavior: baseline data}
  - Decided 2026-10-29: done by `fail-the-gate-on-stale-rows`, whose stale-row check dropped them with Lagrange's other 21 stale surface rows.
- [x] 1.4 Report baseline rows whose module no longer exists. Verify: gatehouse test with a fixture baseline row for a missing module is reported; oracle: the report line.
  - Decided 2026-10-29: superseded by `testing/FR-303` (archived with `fail-the-gate-on-stale-rows`), which fails on such a row rather than reporting it, overriding this design's "reported, not raised"; `Gatehouse.StaleRowsTest`'s `testing/FR-303/S1` test is the fixture.
