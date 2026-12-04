## Why

`let-extensions-contribute-routes-and-setup` (in progress) moved the web face into extensions: the web kit's children and JSON API, the admin kit's feed, hosting's cold-start plug, and its gateway and loopback routes. Neither product can adopt it as things stand.

- **The kits are not listed.** Both products declare an `extensions` section (`axonn@3c750c545:apps/axonn/lib/axonn/product.ex:68`, `reelsberry@9cc7d9279:apps/reelsberry/lib/reelsberry/product.ex:68`), and a section runs only the extensions it lists. Neither lists `LagrangeWeb.Extension` or `LagrangeAdminWeb.Extension`, so each starts the kits' children itself.
- **Adopting breaks the boot.** Listing a kit while the hand-started children stay starts each child twice. The boot then stops on `{:already_started, _}`, with no word about which line to delete.
- **The checks are silenced.** The shape check (`platform/FR-093`) reports each child beyond the standard ones, but Axonn records a `departure` for every kit child, which silences it. The left-out-default warning (`platform/FR-072/S12`) says nothing about children the product already starts.
- **One operator function is not a command.** `backfill_studio_accounts/0` is not a declared operator command, so Axonn keeps a mix task to call it.

## What Changes

- **A hand-started contributed child is reported with its extension** (`platform/FR-322`). The shape check reports each `Application` child that an installed package's extension contributes. The finding names that extension and says whether the product's `extensions` section lists it. A recorded `departure` for such a child does not silence the finding, because the reason it records cannot hold while the extension starts the same child. `mix lagrange_kernel.upgrade` prints the finding with the other wiring findings.
- **The studio account backfill is an operator command** (`platform/FR-323`). The kernel declares `operators.backfill_studio_accounts`. `mix lagrange.op` runs it in development, and `Lagrange.Platform.Release.op/2` runs it in a release.
- **Adoption.** In the same pin bump, both products list the kits and delete the children the kits contribute, along with the departures recorded for them. Axonn also deletes the operator mix tasks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`:
  - the shape findings name the extension that contributes a hand-started child;
  - the kernel declares the studio account backfill as an operator command.

## Impact

- `lagrange_kernel`:
  - `Lagrange.Product.Shape` matches children against the installed extensions' `children/1`;
  - `Lagrange.Platform.Kernel.operator_commands/0` gains one row.
- Axonn, once it takes the pin:
  - `apps/axonn/lib/axonn/product.ex`:
    - lists `LagrangeWeb.Extension` and `LagrangeAdminWeb.Extension`;
    - drops the departures for `LagrangeWeb.IdentityAnnouncement`, `LagrangeWeb.Auth.Throttle.Counter`, `LagrangeWeb.InternalEndpoint`, `LagrangeAdminWeb.AtlasLive.Feed` and `AxonnWeb.Api.RateLimit.Counter`.
  - `apps/axonn_web/lib/axonn_web/application.ex` drops:
    - those children;
    - the `load_calculations()` call;
    - the `guarded/2` call for the internal endpoint.
  - `apps/axonn_admin/lib/axonn_admin/application.ex` drops the feed.
  - Four mix tasks are deleted: `axonn.operators.backfill_studio_accounts`, `axonn.operators.grant_agent_configuration`, `axonn.operators.revoke_agent_configuration` and `axonn.telegram.register`.
  - The files that task 7.1 of `let-extensions-contribute-routes-and-setup` names go in the same bump.
- Reelsberry, once it takes the pin:
  - `apps/reelsberry/lib/reelsberry/product.ex` lists `LagrangeWeb.Extension`, so Reelsberry serves `/api/v1` behind bearer tokens it issues to nobody yet (design D7);
  - `apps/reelsberry_web/lib/reelsberry_web/application.ex` drops the throttle counter and the identity announcement.

## Non-Goals

- **Running a kit the product's section leaves out.** The JSON API under `/api/v1` is a public surface. A product that does not list the kit must not gain it through a pin bump (design D1).
- **`AxonnWeb.EdgeBridge`.** It restarts a script in Axonn's own `ops/dev/`, and Axonn is its only consumer (design D6).
- **Work `let-extensions-contribute-routes-and-setup` already holds:**
  - the rehearsal export (`platform/FR-229`);
  - renamed workers (`platform/FR-230`);
  - the default hosting port (`platform/FR-231`);
  - the `.env` loader (`platform/FR-227`).
- **The extra endpoints Axonn starts** (`FrameEndpoint`, `GalleryEndpoint`, the admin endpoint). They belong to `declare-a-products-live-sessions-and-endpoints`.
- **Rewriting a product's children list automatically** (design D2).

## Evidence

- **Axonn**
  - `axonn@3c750c545:apps/axonn/lib/axonn/product.ex:68-73` lists model access, `Axonn.Environment`, storage, billing and hosting, but neither kit. `:132-160` records departures for each kit child it starts.
  - `apps/axonn_web/lib/axonn_web/application.ex`:
    - `:11` calls `AxonnWeb.Api.OpenApi.load_calculations()`, which `LagrangeWeb.Extension.boot/0` already does;
    - `:22`, `:25` and `:33` start `IdentityAnnouncement`, `Auth.Throttle.Counter` and a guarded `InternalEndpoint`, all of which `LagrangeWeb.Extension.children/1` returns;
    - `guarded/2` (`:49-52`) repeats the extension's `InternalEndpoint.Guard.verify!/1`.
  - `axonn@3c750c545:apps/axonn_admin/lib/axonn_admin/application.ex:20` starts `LagrangeAdminWeb.AtlasLive.Feed`, the admin kit extension's only child.
  - `axonn@3c750c545:apps/axonn/lib/mix/tasks/axonn.operators.backfill_studio_accounts.ex:19` calls `Lagrange.Operators.Commands.backfill_studio_accounts/0`.
- **Reelsberry**
  - `reelsberry@9cc7d9279:apps/reelsberry/lib/reelsberry/product.ex:68-73` lists billing, model access, storage and `Reelsberry.Previz.Extension`.
  - `apps/reelsberry_web/lib/reelsberry_web/application.ex` starts `LagrangeWeb.Auth.Throttle.Counter` and `LagrangeWeb.IdentityAnnouncement`.
- **Lagrange**
  - `packages/lagrange_web_kit/mix.exs:39` and `packages/lagrange_admin_kit/mix.exs:40` list the kits under `default:`. `Lagrange.Platform.Application.extensions/1` returns the defaults only when the section is absent.
  - `Lagrange.Product.Shape.children/1` reports a child beyond `Lagrange.Platform`, `Phoenix.PubSub` and `*.Endpoint` unless a departure names it.
  - `Lagrange.Platform.Kernel.operator_commands/0` (`platform_kernel.ex:45-60`) declares five operator functions and `telegram.register`, but not the backfill.
  - The AI gateway's `:app_hosting` check needs no work. `Lagrange.Hosting.Extension` provides `:app_hosting` and contributes `/gateway/v1` only when it is registered, so the hand-written `held/2` in `axonn@3c750c545:apps/axonn_web/lib/axonn_web/gateway_router.ex:23-24` goes away with the router.
- **Axonn's read-config lane, 2026-11-21** (`axonn@lane/read-config-and-routes-through-extensions`, tasks 2.5 and 3.2):
  - Axonn registers `Axonn.Release` as an extension only to declare the `provisioner`, `seed_skills` and `seed_templates` setup steps. Hosting declares `db.provisioner` as an operator command but no `provisioner` setup step, so every hosting product writes that step itself.
  - Registering both kits needs `apps/axonn/mix.exs` to depend on `lagrange_web_kit` and `lagrange_admin_kit`, because `Axonn.Product` names their extension modules; the product app otherwise compiles without the web apps.
  - `axonn.operators.backfill_studio_accounts` is the one operator mix task the lane could not delete.

## Consumers

- `apps/axonn_web/lib/axonn_web/application.ex` and `apps/axonn_admin/lib/axonn_admin/application.ex` hand-start five of the kits' children today. `apps/axonn/lib/mix/tasks/axonn.operators.backfill_studio_accounts.ex` wraps the backfill.
  Cost: one match in `Lagrange.Product.Shape` and one operator command row.
  Escape hatch: a product that wants its own copy of a kit child names the kit under `leaves_out`. The child is then not contributed, and a departure silences the finding as before.
- `apps/reelsberry_web/lib/reelsberry_web/application.ex` hand-starts two of them.
