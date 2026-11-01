## Why

Reelsberry owns its UI kit, while Lagrange supplies utilities and libraries. Today, `lagrange_routes/1` takes only `product:` and hard-codes its layout (`router.ex:38,114,125`), so sign-in, `/organizations` and invitations render the kit's look inside Reelsberry. Reelsberry already has its own `:site` pipeline and cannot apply it to these pages. `shell_pipelines()` also needs `otp_app: :lagrange_kernel` spelled by hand.

## What Changes

- **`lagrange_routes/1` takes a layout, auth overrides and exclusions.** `lagrange_routes(layouts: ReelsberryWeb.Layouts, auth_overrides: [ReelsberryWeb.AuthOverrides], except: [:organizations])`. Defaults keep today's behaviour.
- **`shell_pipelines()` derives `otp_app`.** Hand-spelling it goes.
- **Reelsberry adopts it,** so its sign-in and organization pages use its daisyUI theme.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: what a product can choose about the platform's routes.

## Impact

- `lagrange_web_kit`: `router.ex`, shell pipelines, snapshot.
- `reelsberry_web`: router, `AuthOverrides`, its layouts.
- Axonn: nothing changes, and it stays on the defaults.

## Non-Goals

- Moving the UI kit out of Lagrange. Axonn uses it.
- Theming the admin console.
- Splitting `web_kit`.
- Any change to what an auth page does. Only how it renders.

## Consumers

- Reelsberry.
  Cost: one router call and its own layout and auth overrides.
  Escape hatch: the default layout stays available page by page.
- Axonn.
  Cost: none.
  Escape hatch: not needed.
