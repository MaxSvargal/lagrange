## Context

The loop host 130.17.17.61 runs the loops of Lagrange and of a product as the
loop owner `dev1`, with Postgres on 5432 and the loop units in `app.slice`. The
product is a Phoenix release that reads `DATABASE_URL`, `SECRET_KEY_BASE`,
`PHX_HOST`, `PORT` and its own secrets. Nothing listens on 80 or 443.

## Decisions

D1. The capability lives in the `loop_host` role as `tasks/serve.yml`, imported
last, looped over the rows that carry `serve:`. Reuse: `platform/tasks/caddy_package.yml`
for the pinned Caddy, the `firewall` role with `lagrange_host_allocation: []`,
the generate-once pattern of `accounts/tasks/secrets.yml`. The platform's
tenant path is not used: it needs a Lagrange product release.

D2. The row's account is the row name, nologin, home `/var/lib/<row>`, not in
the loop group. The release lives in `/opt/<row>/releases/<stamp>` with a
`current` link; the unit runs `/opt/<row>/current/bin/<release> start` as the
account with `EnvironmentFile=/etc/<row>/serve.env`, `MemoryMax=2G`,
`CPUWeight=20`, `IOWeight=20`, `RELEASE_DISTRIBUTION=none`.
The account is `<row>-stage` unless `serve.user` names another, because a row may share
its name with the loop group (`resher` on the dev server); paths stay `/opt/<row>`, `/etc/<row>`.

D3. Database: `<row>_staging` on the loop cluster, owner role
`<row>_staging_owner` (migrations) and app role `<row>_staging_app` (DML through
default privileges), scram over 127.0.0.1, passwords generated on the host into
`/etc/<row>/serve.env` (root:<row> 0640) with `no_log`. The dev roles a product
uses in its tests are never reused.

D4. Secrets: `serve.generate` lists env names; each gets 64 random bytes,
base64, once (`creates:`). The basic-auth password is generated the same way
into `/etc/lagrange/serve/<row>/basic_auth` (root 0600); Caddy reads only its
bcrypt hash, made by `caddy hash-password` from stdin. The person reads the
password once on the host.

D5. Caddy: one site per serving row, `basic_auth`, `header X-Robots-Tag noindex`,
`reverse_proxy 127.0.0.1:<port>`; automatic TLS for the domain. Plain HTTP
redirects to HTTPS, so the password never crosses in clear.

D6. `lagrange-serve ROW DIR` (root, sudoers entry for the loop owner only, that
one command): copy DIR to a new release dir, chown to the row, run
`bin/<release> eval "<migrate>"` as the row with the owner role's URL, swap
`current`, restart the unit, probe `http://127.0.0.1:<port>/` for a non-5xx
answer within 60 s; on failure swap `current` back, restart and exit 1. Keep the
last three releases.

D7. `LoopRows.check/1` refuses a `serve:` without domain, port, release or
migrate, a port in the reserved list (22, 80, 443, 2019, 3900-3903, 4000,
5432, 5433, 6432, 9000) or in a slot range, a row name equal to the loop group
or an account, and a `generate` entry that is not an env name. Names in
`generate` are not credentials and pass the credential check.

D8. `loop: [staging: [deploy: ARGV]]`: when set, `Staging` runs ARGV in the
clean scratch worktree at H instead of `mix host.deploy --host HOST --json`,
with the same env; exit 0 is success, any other exit is a failed deploy with no
rollback (the install script already swapped back). `host:` stays the name in
the tag and the hold. The digest is read from the command's last line when it
starts with `digest `, else the tag says `digest: none`.

## Risks

- The firewall role replaces ufw; a ufw rule not declared in the inventory is
  lost. Read `mix host.converge --check` before applying.
- The provider firewall must allow 80 and 443 for ACME.
- The staging shares the loop host's CPU; the slice caps it.
- `deployment/FR-247` says a loop host serves nothing; FR-345 narrows that to
  "serves only its rows' `serve:` stagings". When the converge change is
  archived its text is adjusted by this change's archive.
