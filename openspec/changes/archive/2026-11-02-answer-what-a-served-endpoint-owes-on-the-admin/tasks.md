## 1. The admin endpoint

- [x] 1.1 Mount `LagrangeWeb.Plugs.Health` beside `LagrangeWebKit.Serving`. Verify: `admin-console/FR-061/S1`, `S2`, and `S3` under `force_ssl`, through the kit's endpoint.
- [x] 1.2 Hold the cookie and the socket check in the kit. Verify: `admin-console/FR-001/S3`, `S4`.

## 2. The doctor

- [x] 2.1 Add `Lagrange.Product.NamedModules` and report it from `mix lagrange.doctor`. Verify: `platform/FR-073/S4`, and a run over Axonn's `application.ex` before `aca5d1a7d` names `LagrangeAdminWeb.Telemetry` while its current source and Reelsberry's name nothing.
