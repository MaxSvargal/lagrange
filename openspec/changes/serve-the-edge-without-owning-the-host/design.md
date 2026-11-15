## Context

The role assumes it owns `/etc/caddy/Caddyfile` and every `*.caddy` file in
`/etc/caddy/serve`. On a host that other things share (xray on :443, a
hand-made static site) neither holds. The incident of 2026-11-15 is the record;
no timing claim is made here.

## Decisions

D1. Global options are inventory, not a template constant. The variable
`lagrange_serve_caddy_global` is a map with the keys `https_port`,
`http_port` (integers 1-65535, different from each other), `auto_https` (one of
`off`, `disable_redirects`, `disable_certs`, `ignore_loaded_certs`),
`default_sni` (a host name) and `protocols` (a non-empty list from `h1`, `h2`,
`h3`, rendered inside `servers { protocols ... }`). Any other key refuses the
declaration, as `LoopRows` refuses an unknown credential-shaped key: a free-form
passthrough would let the next incident be a typo. The template renders the
block only for keys that are set and renders no block when the map is empty,
so the default output is exactly the current two lines. Checked by a new
`LagrangeHost.ServeEdge.check_global/1` in the same preflight that runs
`LoopRows.check/1`, before any command runs.

D2. Ports are checked by a small script `files/lagrange-serve-ports`, run
before the Caddyfile is written. Its input is the port list the template
resolves (`https_port`, default 443, and `http_port`, default 80; the admin
endpoint on 2019 stays out because caddy owns it). For each port it reads
`ss -H -ltnp "sport = :PORT"`; a listener whose process is `caddy` or no
listener passes, any other process refuses with
`PORT is held by PROCESS; set lagrange_serve_caddy_global.https_port or stop it`
and exit 1. A first converge, with caddy not yet installed, finds no listener
and passes. Then the Caddyfile task uses `validate: caddy validate --adapter
caddyfile --config %s`, so the new text is checked before it replaces the old.
The existing post-write validate step stays for the site files.

D3. The header is the contract between the role and the files it wrote. Every
site template begins with a line starting `# Written by the loop_host role`
(the prefix, not the whole line, so a later requirement number in the line does
not strand old files). A script `files/lagrange-serve-sites DIR KEEP...` removes
a `*.caddy` file only when it is not in KEEP and its first line starts with that
prefix; it prints `removed PATH` and `kept-foreign PATH` lines. The role prints
the `kept-foreign` lines in the converge output as a warning and does not fail,
because a foreign file is the host owner's, not an error. A hand-made file whose
name equals a loop row is the one case the role writes over today; that case is
D5.

D4. A static site row lives in `lagrange_serve_static_sites`, a list of maps:
`name` (the site file stem: lowercase a-z, 0-9 and `-` with `.` between them, so a hand-made file named after its domain can be adopted; see `scr/001`), `domains` (non-empty list of host
names), `root` (absolute directory), optional `encode` (list from `gzip`,
`zstd`) and `header_remove` (list of header names). The template renders
`domains` joined by `, `, `root * ROOT`, `encode`, `header -NAME` and
`file_server`; no basic auth, because these are public sites. Names must not
equal a loop row name. The firewall and Caddy install already run for serving
rows; `serve.yml` now runs when either variable lists a row.
`LagrangeHost.ServeEdge.check_static/1` refuses a missing key, a relative
`root`, an unknown `encode` value, a duplicate or row-colliding name and a
domain already used by a serving row.

D5. Adopting a hand-made site. A row whose target file exists without the header
is refused with a finding naming the file, unless the row sets `adopt: true`.
With `adopt: true` the role copies the old text to `NAME.caddy.pre-adopt` (the
suffix keeps it out of the `*.caddy` import and out of pruning) once, then writes
the row. After one converge the file carries the header and the row owns it. The
copy means a wrong row loses nothing.

D6. Rendering and behavior are tested with the fixtures the `serve` tests
already use (`render.sh`, a fake `ss`, a fake release directory); no test
touches a real Caddy. The Molecule scenario the loop host uses gets one extra
check at the end (task 4.1): a converge with a foreign site file and a held
port.

## Alternatives

- Keep the Caddyfile hand-owned and have the role only write `serve/*.caddy`:
  rejected, because the role installs Caddy on a fresh loop host and must give it
  a working Caddyfile there; the default output stays for that case.
- Free-form `lagrange_serve_caddy_global_raw`: rejected in D1.
- Check ports with `caddy adapt` plus a socket bind: rejected, bind tests race
  with the running caddy; `ss` names the holder, which the finding needs.

## Risks

- `ss` output differs between iproute2 versions; the script reads only the
  process name inside `users:(("NAME",...` and a test fixes that shape.
- A converge that sets `https_port` equal to a port a non-caddy process holds is
  refused even if the owner meant to stop that process; the finding says what to
  do and the second converge passes.
