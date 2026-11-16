## Why

On 2026-11-15 on the loop host `dev1`, `mix host.converge -- --tags loop_host`
ran `tasks/serve.yml` and `serve_row.yml` of the `loop_host` role
(`deployment/FR-345`) and did two things to a machine it only shares. It
rewrote `/etc/caddy/Caddyfile` from `serve-Caddyfile.j2`, which holds only an
`import` line, and so dropped the host's global options (`https_port 8443`,
`auto_https disable_redirects`, `default_sni`, `servers { protocols h1 h2 }`).
Another process (xray) holds :443, so the new configuration tried to bind it
and `systemctl reload caddy` failed. It also deleted
`/etc/caddy/serve/<domain>.caddy`, a static `file_server` site the host owner
wrote by hand, because the prune step removes every `*.caddy` file that is not
a serving row. Only the failed reload kept both sites up; the owner restored
the files by hand.

Both are the same fault: the role treats the Caddyfile and the site directory
as wholly its own on a host where they are not.

The role's refusal of a port another process holds is at `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve.yml:10`.

## What Changes

- The Caddyfile global options block comes from the inventory variable
  `lagrange_serve_caddy_global` (typed keys `https_port`, `http_port`,
  `auto_https`, `default_sni`, `protocols`) and is rendered ahead of the
  `import`. With the variable unset the Caddyfile is byte-for-byte today's, so
  hosts that set nothing do not change.
- Before it writes or reloads anything the role checks every port the
  rendered configuration listens on: free, or already held by `caddy`. A port
  held by another process refuses the converge with a finding that names the
  port and the process. The Caddyfile is also validated as written, so an
  invalid file never replaces a working one.
- Pruning removes only site files whose first line is the role's header. Any
  other file in the site directory is named in the converge output and kept.
- A static site row (`lagrange_serve_static_sites`) renders a hand-made
  `file_server` site from the inventory: a domain list, a root directory,
  `encode`, and headers to remove. A hand-made file is replaced only when the
  row says `adopt: true`, and its text is kept beside it.

## Impact

- App `lagrange_host`: role `loop_host` (`tasks/serve.yml`, templates
  `serve-Caddyfile.j2` and a new static-site template, two new scripts under
  `files/`), `LagrangeHost.LoopRows` and a new `LagrangeHost.ServeEdge` check
  for the two new variables, `usage-rules/hosts.md`.
- Product inventory `dev-server-host`: `ops/ansible/inventory/group_vars/all/loop.yml`
  gets the global options; the static row is a person task for the host owner.
- Capability `deployment`: ADDED `deployment/FR-398` to `deployment/FR-401`.
  `deployment/FR-345` stays as approved; these requirements narrow what the
  role may touch and add no key to `serve:`.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve.yml`, the role every loop host runs for a serving row.
- The product inventory `dev-server-host` (`ops/ansible/inventory/group_vars/all/loop.yml`): `lagrange_serve_caddy_global` with the host's current options, and later one `lagrange_serve_static_sites` row for the hand-made static site (person task).
- Any loop host that serves a row: with the variables unset its Caddyfile and converge do not change, except that a foreign site file is now kept and named.

Cost: two inventory variables, two small scripts, one template, one check module and four requirements.
Escape hatch: leave both variables unset and keep foreign files; nothing else changes.
