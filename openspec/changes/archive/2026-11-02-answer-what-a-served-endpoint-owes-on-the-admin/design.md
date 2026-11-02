## Context

The audit compared the kit's endpoint with the two product web endpoints, the web kit's usage rules and
`deployment/FR-070`. `Plug.SSL` is placed by `use Phoenix.Endpoint` ahead of every plug the kit adds, so
`force_ssl` governs the probes as well.

## Decisions

### Health sits next to Serving

Both are answers that cost no session, parser or router, and they sit first for the same reason. Ahead of
`Plug.RequestId` and `Plug.Telemetry`, a probe every second neither logs nor moves the request metrics. Ahead of
`Phoenix.Ecto.CheckRepoStatus` in dev, so a pending migration does not hide it.

### A probe carries no hardening headers

A probe says `ok` or names the repo, and sets `no-store` itself, so it stays ahead of `SecurityHeaders` as
Serving does. Moving `SecurityHeaders` earlier does not reach a parser's error page either, since Phoenix renders
that from the `conn` the endpoint was called with. `FR-013` now names these answers.

### `force_ssl` stays the product's config

No spec requires it. Caddy terminates TLS and redirects plain http, the kit sends HSTS itself and sets `Secure`
explicitly, and Phoenix reads the key at compile time from config the kit cannot default. `Plug.SSL` leaves
`localhost` and `127.0.0.1` alone, so Caddy's active health check on the admin upstream, whose `Host` is the
loopback dial address and which sends no `x-forwarded-proto`, is answered rather than redirected. `FR-061/S3`
holds that behaviour. Caddy 2.11 was run to read the check's request.

### The kit fixes the cookie's policy and derives its keys

Merging over the configured options keeps Axonn's key and salts byte for byte, so no operator is signed out. A
salt is not a secret: the signing key comes from `secret_key_base`. Refusing a departing option at compile time
would ask a product to delete config for a result the kit can supply.

### Refusing `check_origin: false` through `compile_env`

A narrower check stays the product's, since a dev listener needs more origins. Only `false` breaks `FR-001`.
`compile_env` also catches `runtime.exs`: a value that differs from the compiled one stops the boot.

### The removed-module check lives in the doctor task

A release holds no source, so it cannot run at boot. The doctor is what a deploy runs first. The known set is the
atom table of every framework beam in the build, because a bare `Lagrange.TaskSupervisor` in product code is a
process name, indistinguishable from a module by position. A branch under `Application.compile_env` or `Mix.env`
is left out, because a route to a test kit's page sits there and that page exists only in a test build. Run over
Axonn's dev, prod and test builds and Reelsberry's test build it finds nothing. Over Axonn's `application.ex` before `aca5d1a7d` it finds `LagrangeAdminWeb.Telemetry`. An atom only
in a framework literal is not in the table, and `--skip named_modules` is the way past such a name.

## Risks / Trade-offs

- A product's dev server over plain http on a browser that refuses `Secure` on `localhost` loses the cookie. Axonn
  has run this way already; the installer writes the same settings.
