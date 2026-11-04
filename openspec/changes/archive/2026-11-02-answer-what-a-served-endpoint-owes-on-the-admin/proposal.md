## Why

`GET /health` on a booted admin endpoint answers 404. `LagrangeAdminKit.Endpoint` mounts
`LagrangeWebKit.Serving` and leaves out `LagrangeWeb.Plugs.Health`, which the web kit's usage rules
ask of every endpoint. An audit of what the platform asks of a served endpoint found two more gaps. The cookie
`admin-console/FR-001` requires is whatever the product's config says, so a mount with a shorter
`session_options` serves a `Lax`, unencrypted cookie. And `check_origin: false` compiles.

A product that still named `LagrangeAdminWeb.Telemetry` after the pin removed it crashed at admin boot
with `mix lagrange.doctor` passing. A bare module name in a child list compiles without a warning, and the
doctor does not start the tree.

## What Changes

- `use LagrangeAdminKit.Endpoint` answers `/health` ahead of the session, parsers and router.
- The kit holds the cookie to `admin-console/FR-001` whatever the product configures. `:session_options` is
  now optional: a missing key or salt comes from the app's name, and a configured one stays.
- A mount that sets `check_origin: false` fails to compile.
- `mix lagrange.doctor` fails on a framework name in a product's shipped source that no compiled framework
  code knows.
- `admin-console/FR-013` says which answers come ahead of its headers.

No new environment variable, secret or required key. Nothing a deploy probes changes.

## Capabilities

### New Capabilities

### Modified Capabilities

- `admin-console`: `FR-061` is new; `FR-001` holds the cookie and the socket check in the kit; `FR-013` states its exceptions.
- `platform`: `FR-073` adds the check for a name the pin removed.

## Impact

`packages/lagrange_admin_kit/lib/lagrange_admin_kit/endpoint.ex`,
`packages/lagrange_kernel/lib/lagrange/product/named_modules.ex` and the doctor task. A product takes the
pin with no code change. A configured `same_site`, `secure`, `http_only` or `domain` that departs from
`FR-001` stops having an effect.
