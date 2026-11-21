## Why

A product author writes two things by hand that the platform already knows.

- **Every live session repeats the shell's hook chain.** `LagrangeWeb.Hooks` documents the order: `:sandbox` first, then the library's `set_otp_app`, `:member`, `:tenant` and `:locale` last. The tenant stage also needs `LagrangeWeb.Hooks.session/1` as the session generator's extra. Nothing assembles that chain, so each product copies it:
  - Axonn's router builds three live sessions by hand (`axonn@3c750c545:apps/axonn_web/lib/axonn_web/router.ex:150-160` and `:177-187`). Its comments explain that the library's macros ignore `LagrangeWeb.live_view/0`'s `on_mount`, so the sandbox hook is prepended by hand.
  - Reelsberry's studio session lists the same four stages (`reelsberry@9cc7d9279:apps/reelsberry_web/lib/reelsberry_web/router.ex:104-114`).

  A session that drops `:tenant`, or puts it before `:member`, compiles and serves. The first sign is a refusal or an unscoped page in production.
- **Every endpoint beyond the main one is wired in four places.** Axonn serves a design frame, a gallery and an admin app, each on its own origin. For each one it:
  - writes the port and url in `config/runtime.exs`;
  - starts the endpoint in an application;
  - runs a guard that refuses the main endpoint's origin;
  - records a departure so the shape check stays quiet.

  The admin endpoint also needs a supervisor that starts it only when `LAGRANGE_ADMIN_HOST` is set.

## What Changes

- **One macro builds a live session with the shell's chain** (`web-shell/FR-448`).
  - `lagrange_live_session name, scope: :public | :account | :tenant` expands to Phoenix's `live_session`.
  - It supplies the AshAuthentication session generator (with `LagrangeWeb.Hooks.session/1` for `:tenant`) and the hooks in the documented order.
  - The product's own `on_mount` hooks follow the shell's. Any other `live_session` option passes through.
- **A product declares its extra endpoints** (`platform/FR-327`). An `endpoints` section in the product declaration names each endpoint, its port variable and default port, and where its host comes from: a label on the base domain, or a variable. From the declaration:
  - `Lagrange.Product.Runtime` writes the endpoint's `url` and `http` and turns the server on, once the host resolves;
  - the web kit's extension starts the endpoint, but only when its host is set, and logs why otherwise;
  - the shape check counts a declared endpoint as wired.
- **An isolated endpoint never starts on the product's origin** (`platform/FR-328`). An endpoint declared `isolated: true` refuses to start when its origin equals the main endpoint's, which is the check each Axonn guard makes today.
- **Adoption.**
  - Axonn replaces its three live sessions with the macro.
  - It declares the frame, gallery and admin endpoints.
  - It deletes the endpoint blocks of `config/runtime.exs`, the two guards, `guarded/2`, `AxonnAdmin.Application`'s endpoint branch and the endpoint departures.
  - Reelsberry replaces its studio session with the macro.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: a live session macro with the shell's hook chain.
- `platform`: the product declaration names its extra endpoints, and an isolated endpoint refuses the product's origin.

## Impact

- **`lagrange_web_kit`:**
  - `LagrangeWeb.Router` gains `lagrange_live_session/3`.
  - `LagrangeWeb.Extension.children/1` returns the declared endpoints and checks the isolated ones.
- **`lagrange_kernel`:**
  - `Lagrange.Product.Dsl` gains the `endpoints` section, and `Lagrange.Product.Info` gains `endpoints/1`.
  - `Lagrange.Product.Runtime.config/2` derives the endpoint rows.
  - `Lagrange.Product.Shape.children/1` treats a declared endpoint as wired.
- **Order:** `LagrangeWeb.Extension.children/1` returns the endpoints only for a product whose `extensions` section lists the web kit. `finish-the-extension-surface-for-products` (`platform/FR-322`) is what tells both products to list it, so it lands first.
- **Axonn**, once it takes the pin:
  - `apps/axonn_web/lib/axonn_web/router.ex` uses the macro;
  - `apps/axonn/lib/axonn/product.ex` declares the endpoints;
  - `config/runtime.exs` drops `:133-157` and `:229-257`;
  - `apps/axonn_web/lib/axonn_web/frame_endpoint/guard.ex`, `apps/axonn_web/lib/axonn_web/gallery_endpoint/guard.ex` and `guarded/2` go;
  - `AxonnAdmin.Application` keeps only what is not an endpoint.
- **Reelsberry**, once it takes the pin: `apps/reelsberry_web/lib/reelsberry_web/router.ex` uses the macro.

## Non-Goals

- **Running the admin kit's own endpoint.** `generate-a-product-that-boots-from-its-declaration` (D3) already returns it from the admin kit's extension only when its host key is set. This change gives a product's own endpoints the same rule.
- **A finding for hand-written live sessions.** The hooks keep their names and order, so a hand-written session keeps working, and the macro is adopted at the author's pace.
- **Endpoint TLS, the proxy and DNS.** The host's Caddy and `lagrange_host` keep serving each origin. The declaration only writes the BEAM side.
- **The identity routes' hooks.** The `:identity` stage is passed by `lagrange_routes/1`, unchanged.
- **The internal endpoint.** `LagrangeWeb.InternalEndpoint` stays the web kit's; its port row moves in `derive-every-platform-setting-from-config-keys` if task 1.1 of that change lists `INTERNAL_PORT`.

## Evidence

- **Axonn**
  - The router:
    - `axonn@3c750c545:apps/axonn_web/lib/axonn_web/router.ex:13-20` builds `@auth_on_mount` and `@locale_hook` by hand, with comments on the ordering.
    - `:63` builds the public session, `:150-160` the account session, and `:177-187` the tenant session.
  - `axonn@3c750c545:config/runtime.exs:133-157` writes the frame, internal and gallery endpoints' `url`, `http` and `server`.
  - `axonn@3c750c545:config/runtime.exs:229-257` writes the admin endpoint only when `LAGRANGE_ADMIN_HOST` is set.
  - `axonn@3c750c545:apps/axonn_web/lib/axonn_web/application.ex:36-38` starts the two endpoints through `guarded/2` (`:49-53`).
  - `axonn@3c750c545:apps/axonn_web/lib/axonn_web/frame_endpoint/guard.ex:22-40` refuses a missing origin or Studio's own, and the gallery guard repeats it.
  - `axonn@3c750c545:apps/axonn_admin/lib/axonn_admin/application.ex:19-36` starts the admin endpoint only with a host, and logs otherwise.
  - `axonn@3c750c545:apps/axonn/lib/axonn/product.ex:162-170` records the two endpoints as departures.
- **Reelsberry**
  - `reelsberry@9cc7d9279:apps/reelsberry_web/lib/reelsberry_web/router.ex:104-114` lists `:sandbox`, `:member`, `:tenant` and `:locale` by hand, then its own hook.
- **Lagrange**
  - `packages/lagrange_web_kit/lib/lagrange_web/hooks.ex:2-20` documents the order and the session generator, but nothing applies them.
  - `packages/lagrange_web_kit/lib/lagrange_web.ex:64-67` says the sandbox hook must be prepended in every product router.
  - `packages/lagrange_web_kit/lib/lagrange_web_kit/origin.ex:14-25` already reads an endpoint's origin from its configuration.

## Consumers

- `apps/axonn_web/lib/axonn_web/router.ex` in Axonn builds three live sessions by hand, and its runtime config, two guards and two applications wire three extra endpoints.
  Cost: one router macro, one declaration section, a row derivation and one start check.
  Escape hatch: Phoenix's `live_session` still works with the hooks listed by hand, and an endpoint left out of the section can still be started by the product with a departure.
- `apps/reelsberry_web/lib/reelsberry_web/router.ex` in Reelsberry builds its studio session by hand.
