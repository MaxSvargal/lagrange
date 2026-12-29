## ADDED Requirements

### Requirement: `deployment/FR-398` - the Caddyfile global options come from the inventory

The `loop_host` role SHALL render the Caddyfile's global options block from
`lagrange_serve_caddy_global`, ahead of the `import` of the site directory. The
variable SHALL accept only the keys `https_port` and `http_port` (integers 1 to
65535, different from each other), `auto_https` (`off`, `disable_redirects`,
`disable_certs` or `ignore_loaded_certs`), `default_sni` (a host name) and
`protocols` (a non-empty list of `h1`, `h2` and `h3`); `LagrangeHost.ServeEdge.check_global/1`
SHALL refuse any other key or a value outside these before any command runs,
naming the key. The block SHALL hold a line for each key that is set and SHALL be
absent when none is set, so the output with the variable unset SHALL equal the
output before this requirement.

#### Scenario: an unset variable renders today's Caddyfile {#deployment/FR-398/S1}

- GIVEN a loop host whose inventory does not set `lagrange_serve_caddy_global`
- WHEN the Caddyfile template is rendered
- THEN the text is the header line and the `import` line, byte for byte as before

#### Scenario: the keys render as global options {#deployment/FR-398/S2}

- GIVEN `https_port: 8443`, `auto_https: disable_redirects`, `default_sni: "edge.example.test"` and `protocols: [h1, h2]`
- WHEN the Caddyfile template is rendered
- THEN a global block before the `import` holds `https_port 8443`, `auto_https disable_redirects`, `default_sni edge.example.test` and `servers { protocols h1 h2 }`

#### Scenario: an unknown key or a bad value is refused {#deployment/FR-398/S3}

- GIVEN `lagrange_serve_caddy_global` with the key `admin` or with `https_port: 70000`
- WHEN `LagrangeHost.ServeEdge.check_global/1` runs
- THEN it returns an error that names the key and no file is written

### Requirement: `deployment/FR-399` - a held port refuses the converge

Before the role writes the Caddyfile or reloads Caddy, it SHALL check every port
the rendered configuration listens on (`https_port`, default 443, and
`http_port`, default 80). A port with no listener or one held by `caddy` SHALL
pass. A port held by another process SHALL refuse the converge with a finding
that names the port and the process, and the Caddyfile and the site files SHALL
stay as they were. The role SHALL write the Caddyfile only through
`caddy validate`, so an invalid text never replaces a working one.

#### Scenario: a port held by another process names the holder {#deployment/FR-399/S1}

- GIVEN `ss` reports `xray` listening on 443 and the configuration listens on 443
- WHEN `lagrange-serve-ports 443 80` runs
- THEN it exits 1 and prints a line naming port 443 and `xray`

#### Scenario: free ports and ports caddy holds pass {#deployment/FR-399/S2}

- GIVEN 80 is free and `caddy` holds 8443
- WHEN `lagrange-serve-ports 8443 80` runs
- THEN it exits 0 and prints nothing

#### Scenario: a refusal leaves the host's files alone {#deployment/FR-399/S3}

- GIVEN the check of S1 refuses
- WHEN the role's tasks are read in order
- THEN the port check comes before the task that writes the Caddyfile and before any reload, and the Caddyfile task validates the text with `caddy validate` before it replaces the file

### Requirement: `deployment/FR-400` - pruning removes only what the role wrote

The role SHALL remove a `*.caddy` file in the site directory only when it is not
a current row's site and its first line starts with `# Written by the loop_host
role`. Every other file in the directory SHALL be kept, and the converge output
SHALL name each kept file that is not the role's, as a warning that does not fail
the converge.

#### Scenario: a hand-made site survives {#deployment/FR-400/S1}

- GIVEN the site directory holds `shop.caddy` (header, no longer a row) and `old.example.test.caddy` (no header)
- WHEN `lagrange-serve-sites DIR` runs with no kept rows
- THEN `shop.caddy` is removed, `old.example.test.caddy` is untouched, and the output holds `removed` for the first and `kept-foreign` for the second

#### Scenario: a current row's site is not pruned {#deployment/FR-400/S2}

- GIVEN `shop.caddy` carries the header and `shop` is a serving row
- WHEN `lagrange-serve-sites DIR shop` runs
- THEN `shop.caddy` stays and the output is empty

### Requirement: `deployment/FR-401` - a static site can be an inventory row

A row of `lagrange_serve_static_sites` with `name`, `domains` (a non-empty list),
`root` (an absolute directory), and optionally `encode` (`gzip`, `zstd`) and
`header_remove` (header names) SHALL render to `NAME.caddy` in the site directory
as a site for all its `domains` with the root, the `encode` line, one
`header -NAME` line for each removed header and `file_server`, beginning with the
role's header line, and without basic auth. `LagrangeHost.ServeEdge.check_static/1`
SHALL refuse a missing key, a relative root, an unknown `encode` value, a name or
a domain that a serving row or another static row already uses. A hand-made file
at the target name that lacks the header SHALL stop the converge with a finding
naming the file unless the row sets `adopt: true`, in which case the role SHALL
first copy the old text to `NAME.caddy.pre-adopt` once.

#### Scenario: a static row renders a file server {#deployment/FR-401/S1}

- GIVEN a row with `domains: [a.example.test, b.example.test]`, `root: /srv/www/a`, `encode: [zstd, gzip]` and `header_remove: [Server]`
- WHEN its site template is rendered
- THEN the text begins with the role's header, holds `a.example.test, b.example.test {`, `root * /srv/www/a`, `encode zstd gzip`, `header -Server` and `file_server`, and holds no `basic_auth`

#### Scenario: a bad static row is refused {#deployment/FR-401/S2}

- GIVEN a static row with `root: www`, or with a domain a serving row already serves
- WHEN `LagrangeHost.ServeEdge.check_static/1` runs
- THEN it returns an error that names the row and the key

#### Scenario: a hand-made file is adopted only on request {#deployment/FR-401/S3}

- GIVEN `/etc/caddy/serve/a.caddy` exists without the header and a static row `a`
- WHEN the role's adopt logic runs without `adopt`, then with `adopt: true`
- THEN the first stops with a finding naming the file and changes nothing; the second leaves `a.caddy.pre-adopt` holding the old text and writes the row's site
