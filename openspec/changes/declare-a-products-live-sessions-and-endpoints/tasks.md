## 1. Live sessions

- [ ] 1.1 Write `web-shell/FR-448/S1` to `S3` in `packages/lagrange_web_kit/test/lagrange_web/live_session_test.exs` over a test router, then add `lagrange_live_session/3` to `LagrangeWeb.Router` by design D1, emitting the stages from `LagrangeWeb.Hooks.hooks/1`. Verify the three scenarios and `router_options_test.exs`. Oracle: S1 fails when `:tenant` is emitted before `:member`. {tokens: 35000}

## 2. Endpoints

- [ ] 2.1 Add the `endpoints` section to `Lagrange.Product.Dsl` and `endpoints/1` to `Lagrange.Product.Info`, derive the endpoint rows in `Lagrange.Product.Runtime.config/2` by design D2, and count a declared endpoint as wired in `Lagrange.Product.Shape.children/1`. Write `platform/FR-327/S1` in `packages/lagrange_kernel/test/lagrange/product/endpoints_test.exs`. Verify the scenario, `runtime_config_test.exs` and `wiring_test.exs`. Oracle: S1 fails when the row is written with `LAGRANGE_BASE_DOMAIN` unset. {tokens: 40000}
- [ ] 2.2 Return the declared endpoints from `LagrangeWeb.Extension.children/1` with the isolated-origin refusal by design D3 and D4, and write `platform/FR-327/S2` and `platform/FR-328/S1` and `S2` in `packages/lagrange_web_kit/test/lagrange_web/extension_test.exs`. Verify the three scenarios. Oracle: `FR-328/S2` fails when the comparison drops the port. {tokens: 30000}

## 3. Gates

- [ ] 3.1 `mix precommit`, the `lagrange_kernel` and `lagrange_web_kit` suites and `mix openspec.check` are green. {no-behavior: gate runs} {tokens: 15000} {tier: standard}

## 4. Products (after the pin)

- [ ] 4.1 Axonn: in one commit,
  - replace the three live sessions in `apps/axonn_web/lib/axonn_web/router.ex` with the macro, deleting `@auth_on_mount` and `@locale_hook`;
  - declare the frame, gallery and admin endpoints in `apps/axonn/lib/axonn/product.ex`, with the frame host's 32-zero tenant label written out under `{:base_domain, ...}` (design D6);
  - delete the endpoint blocks of `config/runtime.exs` (`:133-157` less the internal endpoint, `:244-257`), both endpoint guards, `guarded/2`, the endpoint branch of `AxonnAdmin.Application` and the two endpoint departures.

  Move the guards' tests to the framework scenario or delete them. Verify the Axonn suites the touched files map to, a dev boot that serves the frame and the gallery on their ports, and a boot without `LAGRANGE_ADMIN_HOST` that logs the admin endpoint as off. Oracle: a dev config with the frame on the studio's port refuses to boot. {tokens: 60000}
- [ ] 4.2 Reelsberry: replace the studio session in `apps/reelsberry_web/lib/reelsberry_web/router.ex` with `lagrange_live_session :studio, scope: :tenant, on_mount: [ReelsberryWeb.StudioHook], layout: ...`. Verify the `reelsberry_web` suite and a dev boot that signs in and opens a project. Oracle: the router lists no `LagrangeWeb.Hooks` stage by name. {tokens: 15000}
