## Context

`serve_row.yml` makes each serving row's secrets once on the host under
`/etc/lagrange/serve/<row>/` (root 0700): `basic_auth` (64 hex characters) and
`basic_auth.hash` (bcrypt, from `caddy hash-password`). It reads them back with
`slurp` into `lagrange_serve_values` (`no_log`), and `serve-site.caddy.j2`
renders the site from them into `/etc/caddy/serve/<row>.caddy` (root:caddy
0640). No access log is configured for these sites. The person reads the
password with `sudo cat` on the host today.

## Decisions

D1. Two derived values, made by the same generate-once shell task. After the
hash step, the task writes `enter_link` and `enter_cookie` when either is
missing or older than `basic_auth`:

    printf 'lagrange-enter-link\n%s\n' "$(cat "$d/basic_auth")" | sha256sum | cut -c1-64
    printf 'lagrange-enter-cookie\n%s\n' "$(cat "$d/basic_auth")" | sha256sum | cut -c1-64

The label comes first and the secret has a fixed length, so knowing one value
gives no way to the other or to the password. `printf` is a shell builtin, so
the password never appears in a process list. Both files are root 0600, like
`basic_auth`. They follow the password: deleting `basic_auth` and converging
makes a new password, hash, token and cookie, and every old cookie stops
working. A second converge writes nothing (`deployment/FR-345/S2` still holds).
The token and the cookie differ so that the value a browser stores is not the
value someone types or pastes.

D2. The values reach Caddy through `lagrange_serve_values`: the slurp list of
`serve_row.yml` gains `enter_link` and `enter_cookie`. Nothing goes into the
inventory, the repository or a log; the site task already runs with `no_log`.

D3. The site, plain Caddyfile only:

    {{ domain }} {
    	header X-Robots-Tag noindex
    	@lagrange_enter path /_lagrange/enter/{{ enter_link }}
    	handle @lagrange_enter {
    		header Set-Cookie "__Host-lagrange_enter={{ enter_cookie }}; Path=/; Max-Age=2592000; Secure; HttpOnly; SameSite=Lax"
    		redir / 302
    	}
    	@lagrange_entered header_regexp Cookie (^|;\s*)__Host-lagrange_enter={{ enter_cookie }}(;|$)
    	handle @lagrange_entered {
    		reverse_proxy 127.0.0.1:{{ port }}
    	}
    	handle {
    		basic_auth { {{ row }} {{ hash }} }
    		reverse_proxy 127.0.0.1:{{ port }}
    	}
    }

`handle` blocks are mutually exclusive and keep their order, so the entry path
wins even with a cookie, the cookie path comes next, and the last block is
today's site. A wrong token is just a path the first matcher does not match,
so it falls to basic auth and gets 401 with the usual challenge: no hint that
the path exists. The `__Host-` prefix makes the browser refuse the cookie
unless it is `Secure`, has `Path=/` and no `Domain`, so it stays host-only
as the framework's own session cookies do. `Max-Age` is 30 days; the token itself
lives until the password rotates. Go's HTTP/2 server joins split `Cookie`
fields with `; `, so the anchored regexp holds for HTTP/1.1 and HTTP/2.

D4. The cookie value sits in plain text in the site file, which group `caddy`
reads, where today only the bcrypt hash sits. Caddy is the gatekeeper and
already holds the TLS keys; the loop owner is not in group `caddy`. No access
log is added, so the token path is not written to disk by this role.

D5. `lagrange-serve --link ROW` prints `https://$SERVE_DOMAIN/_lagrange/enter/$(cat enter_link)`
and exits 0; a row with no `serve.conf` or no `enter_link` exits 2 naming the
row. `serve.conf.j2` gains `SERVE_DOMAIN`. The flag comes first: the loop
owner's sudoers entry is `lagrange-serve ROW *`, and a row name starts with a
letter or `_` (`LoopRows` `@account`), so no entry can match `--link ROW`. Only
a person with their own sudo prints the link.

D6. `mix host.serve_link ROW [--host NAME]` resolves the loop host from the
inventory (`LagrangeHost.Inventory.resolve/3`, group `loop`) and runs
`sudo -n /usr/local/sbin/lagrange-serve --link ROW` through
`LagrangeHost.Remote.run/5`, streaming the remote output, so the link reaches
the person's terminal and nothing else. A row that is no account name
(`@account` of `LoopRows`) and an unknown option are refused before any
connection. A non-zero
remote exit raises with the status. The task is in `lagrange_host`, beside the
other `host.*` tasks, because the brief's `lagrange.serve` family does not
exist and the person already runs `host.*` from the product's ops root.

D7. The link names `https://DOMAIN/` on the default port. A host whose Caddy
listens on another `https_port` behind a forwarder (dev1: 8443 behind xray on
443) is still reached on 443 from outside, which is the domain's public port.

## Reuse record

- `serve_row.yml` generate-once task and its `-nt` rehash rule: extended, not
  copied.
- `lagrange_serve_values` and the slurp task: extended with two names.
- `LagrangeHost.Remote.run/5` and `LagrangeHost.Inventory.resolve/3`: the
  command's transport, as in `host.run` and `host.logs`.
- `LagrangeHost.Report`: not used for the link, so the token never enters a
  JSON report.
- `test/loop_serve_test.exs` `render/3` harness (`priv/bin/render.sh`): the
  template tests render through it.
- `test/lagrange_serve_script_test.exs` host fixture: the `--link` test reuses it.
- Considered and rejected: Caddy `forward_auth` (needs a service), a Caddy
  plugin (`caddy-security`), signing the token in Jinja (`hash` filter would
  need the raw password slurped into facts).

## Enforcement

- Render tests (`test/loop_serve_entry_test.exs`) assert the three `handle`
  blocks, their order, the cookie attributes and that only the last block
  holds `basic_auth`.
- A shell test of the generate-once task asserts the derived values, their
  stability on a second run and their change when `basic_auth` changes.
- The Molecule verify of the loop host asserts the live answers: 302 with
  `Set-Cookie` on the entry path, 200 with the cookie, 401 on a wrong token and
  on a wrong cookie.
