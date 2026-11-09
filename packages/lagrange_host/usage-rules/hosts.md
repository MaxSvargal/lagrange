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
