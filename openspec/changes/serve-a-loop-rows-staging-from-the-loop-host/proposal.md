## Why

A product that is not yet a Lagrange product (no `use Lagrange.Product`, no
platform release) still needs a staging people can open while its loop builds
it. The loop host is the only machine it has. Today a loop host serves nothing
(`deployment/FR-247`) and the staging deploy of the loop runs only
`mix host.deploy` (`coding-loop/FR-045`), which assumes a platform release with
slots and a health path. The owner asked on 2026-11-12 for the product's
Phoenix interface on the loop host as a dynamic staging behind basic auth,
deployed automatically.

## What Changes

- A loop repository row MAY carry `serve:`: a domain, a local port, the
  release name, a migrate expression, plain env and the names of secrets the
  host generates. The `loop_host` role then serves that row: a nologin
  account named after the row, a database and two roles on the loop's
  Postgres cluster, secrets generated once on the host, Caddy with basic auth
  and `X-Robots-Tag: noindex` in front of `127.0.0.1:PORT`, the firewall
  opening 80 and 443, and a unit `<row>-serve` in a capped slice.
- A root-owned `lagrange-serve ROW DIR` installs a built release for the row:
  copy, migrate as the row's account, swap the `current` link, restart,
  probe; on a failed probe it swaps back and exits 1. The loop owner may run
  it through sudo, and nothing else.
- `LagrangeHost.LoopRows.check/1` validates `serve:`.
- `loop: [staging: [deploy: ARGV]]` replaces `mix host.deploy` in the loop's
  staging deploy with the product's own command; everything else of
  `coding-loop/FR-045` stays.

## Capabilities

- deployment: `deployment/FR-345` (a loop host serves a row's staging behind
  basic auth), `deployment/FR-346` (installing a row's release swaps back on a
  failed probe).
- coding-loop: `coding-loop/FR-309` (the staging deploy runs the product's
  command).

## Impact

`packages/lagrange_host` (role `loop_host`, `LoopRows`), `packages/lagrange_loop`
(`Config`, `Staging`), `usage-rules/hosts.md`. A product with no `serve:` row and
no `deploy:` sees no change. Later, when the product becomes a Lagrange product,
its staging moves to an allocation row (`serve-a-products-staging-beside-its-production`)
and the row's `serve:` is removed.

## Consumers

- `dev-server-host/ops/ansible/inventory/group_vars/all/loop.yml`, the RESHER row: one `serve:` map and one `staging: [deploy:]` line in RESHER's `.gatehouse.exs`, staging at `resher.130-17-17-61.sslip.io`.
- Any product whose loop runs before it is a Lagrange product (the `examples/gatehouse_phoenix` canary included): the same two lines.

Cost: one role task file, one install script, one config key and three requirements.
Escape hatch: remove `serve:` from the row and converge; the loop falls back to `mix host.deploy` when `deploy:` is absent.
