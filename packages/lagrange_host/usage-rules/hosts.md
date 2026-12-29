# Hosts

How a product's machine is described, converged and checked. Package:
`lagrange_host` (roles, Molecule scenarios, `mix host.*`); other packages add
roles under their own `priv/ansible/roles`.

## The playbook is generated

- Each roles directory keeps a `roles.exs` manifest: `roles` with tags,
  `extension`, `parts`, `host`/`tenant`/`products`/`loop`, `vars`, `edge`,
  `deploy`. `LagrangeHost.Playbook` reads them in order: kernel, registered
  extensions, libraries, the product's own.
- `mix lagrange.host.playbook` writes the product's `ops/ansible/site.yml` and
  `group_vars/all/extensions.yml`. Never edit them; `--check` and the
  `host playbook` gate step catch drift.
- The inventory picks the plays: `lagrange_tenants` → host play only,
  `lagrange_host` → tenant play only, neither → both, host first. An owner
  names guests in `lagrange_host_guests`.
- Tag `runtime` marks the roles a push converges; the product lists more in
  `push_tags` in `ops/host.exs`.

## Role variables

- A name more than one role reads is defaulted once, in `roles/host_context`;
  a role that reads one lists `- role: host_context` in `meta/main.yml`.
  (check: packages/lagrange_host/test/host_context_test.exs)
- A `register:` never reuses a default's name: it leaks into the next play.
- A package names no product. `ops/baselines/old_names.tsv` rows only fall.
- A list variable a play sets is platform default + extension part + host part, merged and never replaced. Apt packages: a manifest's `packages:` (a product or extension adds what its tests or hooks run) joins the kernel's in the loop play's `lagrange_base_extra_packages`; an inventory adds its own in `group_vars` as `lagrange_base_host_packages`, which no play sets. Never put a package in `vars:`, where it would hide the inventory's.
  Held by `packages/lagrange_host/test/base_packages_test.exs`. (check: affected)
- A product that finds a Chrome on the PATH (a PDF print, a headless check) declares it on its repository row as `headless_browser: {source: chrome_for_testing, version: V, sha256: H}`: the role installs that exact version, verified by H, as `chrome` on every account's PATH with an AppArmor profile for its sandbox (`deployment/FR-1609`, `deployment/FR-1610`). Bump it by changing V and H together: H is `sha256sum` of `chrome-linux64.zip` of V. Never install a snap or distribution chromium, and never set `kernel.apparmor_restrict_unprivileged_userns=0` or pass `--no-sandbox`.
  Held by `packages/lagrange_host/test/loop_host_headless_browser_test.exs`. (check: affected)

## Sending mail from the host

- `lagrange_mail: true` in a host's vars installs the `mail` role: a
  send-only Postfix on loopback submission (587) with SASL logins and an
  OpenDKIM signer. Without it the host gets no package, unit, key, alert
  check or relay login (`deployment/FR-364`).
- Each product row with `mail_domain:` gets a login `<name>@<lagrange_mail_hostname>`
  that may send only from its domain, a password in
  `/etc/<name>/secrets/LAGRANGE_MAIL_RELAY_PASSWORD` and a DKIM key in
  `/etc/<name>/secrets/dkim-<selector>.private`, each generated once. A
  single-product host sets `lagrange_mail_domain` instead.
- `lagrange_mail_hostname` (the host's FQDN) is the HELO name and the name
  every address's reverse DNS must give. `lagrange_mail_relayhost` sends
  through an upstream smarthost instead of direct delivery.
- `lagrange_mail_smarthost_login` names the login of that smarthost (a username is
  no secret). Its password is the file `mail-smarthost-password` in the host's
  secrets directory, so the escrow carries it. With a login set the role
  writes `/etc/postfix/sasl_passwd` and its `.db` (root, mode 0600), turns on
  `smtp_sasl_auth_enable` and `smtp_tls_security_level = encrypt`, and dials
  port 587 unless `lagrange_mail_relayhost` names another port. A login with
  no password file stops the converge before any mail file is written. Unset,
  the relay renders as before. The `mail-deferred` alert says "smarthost
  login refused by <host>" when a deferred message's last reason is
  `SASL authentication failed`, and never prints the login. (check: package_tests)
- The DKIM key lives in the secrets directory, so the escrow carries it with
  the other secrets. On a rebuilt host, put the secrets directory back from
  the escrow before the first converge: a converge without it generates a
  new key, and the DKIM record DNS publishes no longer verifies
  (`mix host.mail_records` names it as differing).
- The alerting role watches `postfix.service` and `opendkim.service` and
  raises `mail-deferred` with `<domain>: <count>` lines for mail deferred
  longer than `lagrange_mail_deferred_age` (3600 s).
- `mix host.mail_records [--host NAME]` prints the SPF mechanism, DKIM
  record, starting DMARC record and reverse name each domain needs, checks
  them in DNS, names each missing or differing one and exits 1 when any
  does (`deployment/FR-365`). It changes nothing and prints no private key.

## Converging a real host

From the product checkout: `set -a; . <main checkout>/.env; set +a`, then
`mix host.converge` (`--check` shows the diff, `--host NAME` picks one).
A worktree has no `.env`; source the main checkout's. Every role must report
`changed=0` on a second run.

The drift unit `<product>-drift` re-runs the site in check mode from
`/opt/<product>/build` and writes `/var/lib/<product>/drift.json`, with the tree
commit, `deps/lagrange` commit and pin it read. A move of the tree or of its
`deps/lagrange` starts it; it writes a summary only of a run during which
neither moved and the framework stood at its pin (`deployment/FR-550`).
`lagrange-status` reports the summary, and one of an older tree or an
unsettled one reads as pending.

### The git primary of a fleet

The fleet file's `primary:` names the one host whose mirrors take pushes
(`deployment/FR-2042`); without it the first loop row is the primary. Each
product's chain starts there, and every other holder is a forward target: its
mirror holds `lagrange-forward-target` and its pre-receive hook admits only a
push whose `lagrange-forward` push option names a host that forwards to it,
refusing any other with the primary's url (`deployment/FR-2043`). The guard
arms when a listed forwarder first sends that option; until then the target
admits a push without it and warns, and a forward to a mirror that advertises
no push options goes without one, so fleet hosts converge in any order
(`deployment/FR-2047`). Loops,
lanes and the train push to their own host's mirror, so they push to the
primary only where they run on it; the train runs on the primary alone
(`deployment/FR-2045`). A row's own `forward:` to a fleet host is refused.

Each fleet product's mirror forwards to the next holder of its chain and to
no other host: the fleet's forward replaces a row's own `forward:` for that
product, and the converge prints `mirror NAME: forwards to ...` for each
mirror and `mirror NAME: forward to URL removed, not derived` for a forward
its hook no longer sends (`deployment/FR-2302`). A row of a product the fleet
does not place keeps its own `forward:`.

Claims and ids go to the git primary (`deployment/FR-2303`). On a host
behind a product's chain head, the converge points every checkout's `server`
remote (the `id_remote` of Gatehouse.OpenSpec) at the primary's mirror,
whatever the checkout's `origin` is, so `refs/claims/*` and `refs/ids/*`
are written in one place; the primary itself keeps its own mirror. An armed
forward target refuses a push of `refs/claims/*` or `refs/ids/*` without a
listed forwarder's option, as it does a head or a tag, naming the primary's
url.

Switch the primary from the host repository that holds the fleet, with every
fleet host already converged on a Lagrange that has the guard, in any order:

1. Drain the train on the old primary (`lagrange-trainq` queue empty) and let
   running loops finish their turns.
2. `mix host.fleet primary NAME` (`deployment/FR-2044`). For each shared
   product the old primary pushes every head and tag to NAME, none forced.
   A ref NAME holds that is no fast-forward of the old one stops it here, the
   fleet unchanged: settle that branch on NAME (merge or delete it), then run
   it again. On success it writes `primary: NAME` (a check row NAME becomes a
   loop row, the old primary takes its role) and converges the old primary
   first, NAME next, then every host sharing a product with them. Between the
   first two converges neither mirror takes a client's push; nothing is lost.
3. Commit the fleet file. A host without `dir` is named as skipped: converge
   it from its own repository.

### Moving Garage's home onto its encrypted volume

The `objects` role keeps `lagrange_garage_home` on a LUKS2 volume
(`deployment/FR-1577`) and mounts it over that directory. On a host converged
before, the mount would hide the objects already there, so move them once:

1. `systemctl stop garage`, then `mv /var/lib/garage /var/lib/garage.plain`.
2. Converge. The role generates `OBJECTS_VOLUME_KEY`, makes and opens the
   volume, mounts it at `/var/lib/garage` and starts Garage on an empty home.
3. `systemctl stop garage`; clear the new home except `lost+found`
   (`find /var/lib/garage -mindepth 1 -maxdepth 1 ! -name lost+found -exec rm -rf {} +`);
   `cp -a /var/lib/garage.plain/. /var/lib/garage/`; `systemctl start garage`.
4. Read an object back through the platform, then remove `/var/lib/garage.plain`.
   Its bytes stay on the disk until overwritten.

The escrow must hold `OBJECTS_VOLUME_KEY` before the next restore: a restore
refuses an escrow without it.

## Serving a row's staging from the loop host

A row of `lagrange_loop_repos` with `serve:` (`domain`, `port`, `release`,
`migrate`, optionally `env`, `generate`, `user`, `name`) gets a staging on the
loop host (`deployment/FR-345`), named `<name>`: `serve.name`, else the row's
name. Account `<name>-stage` (or `serve.user`), nologin and outside the loop
group; `/opt/<name>/releases` and `current`; home `/var/lib/<name>`; unit
`<name>-serve`; database `<name>_staging`; env `/etc/<name>/serve.env`; a Caddy
site behind basic auth, user `<name>`, password in
`/etc/lagrange/serve/<name>/basic_auth` (root only); `lagrange-serve <name>`.
`LoopRows.check` refuses a name the host roles' own `/etc` or `/var/lib`
directories hold (`lagrange`, `caddy`, `postgresql`, `systemd` ...), so the
`lagrange` row serves as `serve.name: lagrange-console`. Secrets are made once.
`LoopRows.check` refuses a reserved or slot port, and a host with
`lagrange_tenants` serves no row.

- Serving runs the firewall role: nftables replaces ufw, and only SSH, 80,
  443 and `lagrange_firewall_inbound` stay open. Declare other ports there
  first. `/etc/caddy/Caddyfile` becomes the import of the staging sites.
- The loop owner installs a built release with
  `sudo lagrange-serve ROW DIR` (`deployment/FR-346`): migrate, swap
  `current`, restart, probe 60 s; on no answer `current` goes back and it
  exits 1.
- The loop builds and installs it too: `loop: [staging: [release: [row:, dir:,
  build:, env:]]]` runs `build` (default `mix release --overwrite`) in the
  scratch worktree, then `lagrange-serve ROW DIR` (`coding-loop/FR-398`). A failed
  build or install holds staging without a rollback (`coding-loop/FR-399`).
  `release:` and `deploy:` are exclusive (`coding-loop/FR-400`).

### Entering a staging by link

A browser that shows no basic-auth prompt (the Claude desktop browser pane) enters
by link (`deployment/FR-404`). Never put the password in a URL.

- `mix host.serve_link ROW [--host NAME]` runs `sudo -n lagrange-serve --link ROW`
  on the loop host and prints `https://DOMAIN/_lagrange/enter/<token>`. Only root
  prints it; the loop owner's sudoers entry cannot reach `--link`. A row the
  inventory does not serve, or a row name that is no account name, stops before
  any connection.
- Opening the link sets the `__Host-lagrange_enter` cookie (Secure, HttpOnly,
  SameSite=Lax, Path=/, 30 days) and redirects to `/`. A request with that cookie
  is proxied without basic auth. A wrong token or cookie gets basic auth, with no
  hint that a link exists.
- The token and cookie are derived from the basic-auth password and kept as
  `enter_link` and `enter_cookie` under `/etc/lagrange/serve/<row>/` (root only).
  The repository never holds them. Treat the link like the password.
- To rotate, remove `/etc/lagrange/serve/<row>/basic_auth` and converge. The
  password, the link and the cookie all change; old links and cookies get basic
  auth. Print the new link with `mix host.serve_link ROW`.

### Sharing the edge with other things

A host that other processes share keeps the loop role from owning the edge outright
(`deployment/FR-398` to `deployment/FR-401`).

- `lagrange_serve_caddy_global` renders the Caddyfile global options ahead of the
  `import`: `https_port`, `http_port`, `auto_https`, `default_sni`, `protocols`. Any other
  key, or a value out of range, refuses the declaration naming the key. Unset, the
  Caddyfile is the two lines it always was.
- Before the Caddyfile is written the role runs `lagrange-serve-ports` on the resolved
  `https_port` (default 443) and `http_port` (default 80). A port held by a process other
  than `caddy` refuses the converge with `port N is held by PROCESS`; set the key or stop
  the process, then converge again. The Caddyfile is also validated before it replaces the
  old one.
- Pruning (`lagrange-serve-sites`) removes only a `*.caddy` file whose first line starts
  with `# Written by the loop_host role` and that no row serves. Any other file stays and
  the converge output lists it as `kept-foreign`.
- `lagrange_serve_static_sites` renders a hand-made `file_server` site from rows of `name`,
  `domains`, `root`, optional `encode` (`gzip`, `zstd`) and `header_remove`. A hand-made
  file already at `<name>.caddy` stops the converge unless the row sets `adopt: true`; then
  the old text is kept once as `<name>.caddy.pre-adopt`.
- `lagrange_serve_gate` (`row`, `check`) is one sign-in for several sites: the serving row named by
  `row` and every static row with `port` ask the local service at `check` (`port`, `path`) through Caddy
  `forward_auth`. It answers 2xx with `X-Remote-User`, or the reply the browser gets, and it owns the
  accounts and passwords.
  Two limits: a user of the host can call a gated service on its port and forge `X-Remote-User`; an
  account that repeats another password (the serving row's) is a copy, updated by hand on change.

## Molecule

A scenario runs in a systemd Docker container reached over ssh
(`LIMA_SSH_*`); no Lima install is needed. Run one with its
`:integration_docker` test or `mix host.rehearse NAME`; the product's
`ops/ansible/molecule/NAME` wins over a package's. One takes minutes to tens
of minutes, so run one at a time and only the scenarios your roles reach
(`mix host.scenarios affected RANGE`). A scenario written into a test's tmp dir needs
`git init` there: Molecule drops scenarios git ignores.

## Fault injection by hand

For a file `mix mutate` cannot mutate (YAML, templates, scripts), copy it
to a scratch directory, edit, run the test, copy it back. Never undo with
`git checkout -- FILE`: it also discards your uncommitted change. Record it
as the `Fault-injection:` and `Caught-by:` lines `mix openspec.check` reads.
