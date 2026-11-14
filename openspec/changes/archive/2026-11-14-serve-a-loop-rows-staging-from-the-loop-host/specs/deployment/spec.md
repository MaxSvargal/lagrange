## ADDED Requirements

### Requirement: `deployment/FR-345` - a loop host serves a row's staging behind basic auth

When a loop repository row carries `serve:` with `domain`, `port`, `release`
and `migrate`, the `loop_host` role SHALL create a nologin account named after
the row outside the loop group, a database `<row>_staging` with an owner role
and an app role on the loop's Postgres cluster, the env names under `generate`
and the database passwords generated once on the host into a file only root
and the account read, a basic-auth password generated once into a file only
root reads, a Caddy site for `domain` that asks for basic auth and sets
`X-Robots-Tag: noindex` before it proxies to `127.0.0.1:port`, inbound 80 and
443 on the firewall, and a unit `<row>-serve` in a slice capped at 2G of
memory. A second converge SHALL change nothing and SHALL NOT regenerate a
secret. `LagrangeHost.LoopRows.check/1` SHALL refuse a `serve:` that misses
one of the four keys, names a reserved or slot port, reuses the loop group or
an account as the row name, or lists a `generate` entry that is not an env
name.

#### Scenario: the staging asks for a password {#deployment/FR-345/S1}

- GIVEN a loop row `shop` with `serve: [domain: "shop.example.test", port: 4950, release: "shop", migrate: "Shop.Release.migrate()"]`
- WHEN the loop host converges
- THEN a request to `shop.example.test` without credentials gets 401, the Caddy site proxies to `127.0.0.1:4950`, and the unit `shop-serve` runs as `shop`

#### Scenario: a second converge keeps the secrets {#deployment/FR-345/S2}

- GIVEN the converged host of S1
- WHEN it converges again
- THEN every task reports no change and the generated env file is byte-for-byte the same

#### Scenario: a bad serve row is refused before the play {#deployment/FR-345/S3}

- GIVEN a row whose `serve:` names port 5432
- WHEN `LoopRows.check/1` reads the rows
- THEN it fails naming the row and the reserved port

### Requirement: `deployment/FR-346` - installing a row's release swaps back on a failed probe

`lagrange-serve ROW DIR`, run by the loop owner through sudo, SHALL install the
release in DIR as a new release of ROW, run ROW's `migrate` as ROW's account
with the owner role, point `current` at it, restart `<row>-serve` and probe
`127.0.0.1:port`. When the probe gets no answer below 500 within 60 seconds it
SHALL point `current` back at the previous release, restart the unit and exit
1. It SHALL keep the three newest releases. The sudoers entry SHALL allow the
loop owner this command and no other.

#### Scenario: a good release serves {#deployment/FR-346/S1}

- GIVEN a serving row with release R1 current
- WHEN the owner runs `lagrange-serve shop DIR` with a release that answers 200
- THEN `current` names the new release and the command exits 0

#### Scenario: a broken release is swapped back {#deployment/FR-346/S2}

- GIVEN a serving row with release R1 current
- WHEN the owner runs `lagrange-serve shop DIR` with a release that never answers
- THEN `current` names R1 again, the unit runs R1 and the command exits 1
