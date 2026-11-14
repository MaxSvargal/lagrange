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

## Converging a real host

From the product checkout: `set -a; . <main checkout>/.env; set +a`, then
`mix host.converge` (`--check` shows the diff, `--host NAME` picks one).
A worktree has no `.env`; source the main checkout's. Every role must report
`changed=0` on a second run.

The drift unit `<product>-drift` re-runs the site in check mode from
`/opt/<product>/build` and writes `/var/lib/<product>/drift.json`, with the tree
commit and Lagrange pin it read; `lagrange-status` reports it, and a summary of
an older tree reads as pending.

## Serving a row's staging from the loop host

A row of `lagrange_loop_repos` with `serve:` (`domain`, `port`, `release`,
`migrate`, optionally `env`, `generate`, `user`) gets a staging on the loop
host (`deployment/FR-345`): account `<row>-stage` (or `serve.user`), nologin
and outside the loop group; `/opt/<row>/releases` and `current`; unit
`<row>-serve`; database `<row>_staging`; env `/etc/<row>/serve.env`; a Caddy
site behind basic auth, user `<row>`, password in
`/etc/lagrange/serve/<row>/basic_auth` (root only). Secrets are made once.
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
