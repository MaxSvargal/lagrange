## 1. Fixes

- [ ] 1.1 Guard and CLI driver messages name the config keys they read. Verify: the guard test asserts the message names `Lagrange.Storage.Filesystem, root:`; `git grep -n AXONN_ -- packages/lagrange_engine/lib/lagrange/engine/roles packages/lagrange_model_access/lib/lagrange/model_access/cli` names only `guard.ex:10` and `cli/stream.ex` (the `AXONN_INTEGRATION_CLI` test switch, renamed by `own-names-by-their-reader`).
- [ ] 1.2 Add the `:artifact_recorded` clause to `outward/1`. Verify: a test keyed `webhooks/FR-002` delivers `artifact.recorded`; oracle: the delivered type and data.
- [ ] 1.3 Delete the eight stale rows. Verify: `mix gatehouse.surface` reports no `Axonn.` row. {no-behavior: baseline data}
- [ ] 1.4 Report baseline rows whose module no longer exists. Verify: gatehouse test with a fixture baseline row for a missing module is reported; oracle: the report line.
