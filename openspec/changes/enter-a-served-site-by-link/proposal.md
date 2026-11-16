## Why

A row the `loop_host` role serves (`deployment/FR-345`) is guarded only by
Caddy `basic_auth` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-site.caddy.j2:14`). On 2026-11-15 the owner could not open the RESHER staging
(`resher.130-17-17-61.sslip.io`) in the browser pane of the Claude desktop
app: the pane shows no basic-auth prompt, so the request ends at 401 with no
way in. Putting the password into the URL (`https://user:password@host/`) is
not acceptable: it lands in history and in the address bar, and browsers drop
it anyway.

## What Changes

- Each serving row gets two more values made on the host from its basic-auth
  password: an entry token and a cookie value. They are written beside the
  password, root only, and change when the password changes.
- The row's Caddy site answers `GET /_lagrange/enter/<entry token>` with a
  cookie `__Host-lagrange_enter=<cookie value>` (`Secure`, `HttpOnly`,
  `SameSite=Lax`, `Path=/`, 30 days) and a redirect to `/`. A request that
  carries that cookie is proxied without basic auth. Everything else, a wrong
  token or a wrong cookie included, gets basic auth as today.
- `sudo lagrange-serve --link ROW` on the loop host prints
  `https://DOMAIN/_lagrange/enter/<entry token>`; the loop owner's sudoers
  entry does not allow it. `mix host.serve_link ROW [--host NAME]` runs it over
  ssh from the owner's machine and prints the link. Nothing else prints the
  token.

## Non-Goals

- Per-person links, a revocation list or a link that expires before the
  password rotates. One link per row, rotated with the password.
- Changing what a client that can answer basic auth sees.
- Any route in the product: the entry path is answered by Caddy and never
  reaches the release.
- Caddy plugins or a forward-auth service.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-404` (an entry link lets a browser into a
  served row without a basic-auth prompt). `deployment/FR-345` stays as
  approved: a request without credentials and without the cookie still gets
  401.

## Impact

- App `lagrange_host`: role `loop_host` (`tasks/serve_row.yml`, templates
  `serve-site.caddy.j2` and `serve.conf.j2`), `files/lagrange-serve` (the
  `--link` form), a new mix task `host.serve_link`, `usage-rules/hosts.md`.
- A second converge on a host that already serves a row writes the two new
  value files and the new site once; the row's password, hash and database
  passwords do not change.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-site.caddy.j2`, the site every loop host writes for a serving row: it gains the entry path and the cookie path; basic auth stays for every other request.
- The owner, opening the RESHER staging from the Claude desktop app: `mix host.serve_link resher` in `dev-server-host`, then the printed link in the pane.

Cost: one template block, two derived value files, one script flag, one mix task and one requirement.
Escape hatch: remove the two `handle` blocks from the template; the site is basic auth only again, and the value files are inert.
