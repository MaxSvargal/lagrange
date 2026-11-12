## ADDED Requirements

### Requirement: `deployment/FR-334` - a product's instance is one allocation row

A tenant row MAY set `release`, the release it runs (default: the row's name), and `environment`, one of `production` or `staging` (default: `production`). Every per-instance thing the host derives from a row (serving, build and cutover accounts, `/opt/<row>`, `/etc/<row>`, database and role, generated secrets, ports, release slice, backups and the runtime route namespace) SHALL be named for the row, not for the release, so two rows running one release share no path, account, port or secret. The release SHALL read its row name and environment from its release env at runtime, never from its build. Moving a row to another machine's host repository SHALL need no change outside the two host repositories' data and the product's DNS.

#### Scenario: two rows run one release on one machine {#deployment/FR-334/S1}
- **GIVEN** a host repository listing `axonn` (index 2, environment production) and `axonnstage` (index 3, `release: axonn`, environment staging)
- **WHEN** the allocation and the per-row paths are computed and `mix host.converge --dry-run` runs
- **THEN** it passes, the rows hold disjoint ports and subordinate ids, and the paths, accounts and runtime route prefixes are `axonn` and `axonnstage` respectively

#### Scenario: a row without release or environment converges as before {#deployment/FR-334/S2}
- **GIVEN** a host repository whose one row `demo` sets neither key
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** its generated files are byte for byte those of the base

#### Scenario: moving staging to its own machine is moving its row {#deployment/FR-334/S3}
- **GIVEN** the two rows of S1 on machine M1, and a second host repository for machine M2
- **WHEN** the `axonnstage` row is removed from M1's repository and added, with the same keys, to M2's
- **THEN** both repositories converge, M1 keeps serving `axonn`, M2 serves `axonnstage`, and no file under `packages/` or the product's `lib/` differs

### Requirement: `deployment/FR-335` - the hosting edge serves each row's own base domain

The hosting edge part SHALL render, for each row that names it, an on-demand TLS site covering exactly the row's `base_domain` and its subdomains, and SHALL route those names to that row's slots only. At most one row on a machine MAY set `catch_all: true` under its hosting edge settings; that row alone SHALL also serve every other host name, its custom domains. The machine's one on-demand ask listener SHALL hand each asked name to the ask endpoint of the row whose base domain holds it, else to the catch-all row, else refuse it. A second row setting `catch_all` SHALL be refused before any command runs, naming both rows.

#### Scenario: production and staging rows share the edge {#deployment/FR-335/S1}
- **GIVEN** the rows of `deployment/FR-334/S1` both naming `lagrange_hosting`, `axonn` with `base_domain: axonn.io` and `catch_all: true`, `axonnstage` with `base_domain: stage.axonn.io`
- **WHEN** the edge is rendered and validated
- **THEN** `x.stage.axonn.io` reaches `axonnstage`'s slots, `x.axonn.io` and `shop.example.com` reach `axonn`'s, and the ask listener answers each name from the owning row's ask endpoint

#### Scenario: staging on a separate registrable domain is row config only {#deployment/FR-335/S2}
- **GIVEN** the rows of S1 with `axonnstage`'s `base_domain` changed to `axonn-stage.io` and nothing else changed
- **WHEN** the edge is rendered and validated
- **THEN** `x.axonn-stage.io` reaches `axonnstage`'s slots and `x.axonn.io` reaches `axonn`'s

#### Scenario: a second catch-all is refused {#deployment/FR-335/S3}
- **GIVEN** both rows of S1 setting `catch_all: true`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it raises naming `axonn` and `axonnstage`, and no `ansible-playbook` command runs

#### Scenario: a name no row holds is not issued {#deployment/FR-335/S4}
- **GIVEN** the rows of S1 with no row setting `catch_all`
- **WHEN** the ask listener is asked about `shop.example.com`
- **THEN** it refuses, and no row's ask endpoint is called

### Requirement: `deployment/FR-336` - nested domains warn, and session cookies stay on their host

A converge whose rows place one row's domains under another row's base domain on the same machine SHALL go on and SHALL print one warning naming both rows and both domains, stating that the outer row's subdomains can set cookies the inner row reads and that the two share a domain's reputation. The framework's session cookies SHALL carry the `__Host-` prefix, `Secure`, `Path=/` and no `Domain` attribute.

#### Scenario: a staging row under production's domain warns {#deployment/FR-336/S1}
- **GIVEN** the rows of `deployment/FR-335/S1`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it prints the `ansible-playbook` command and one warning naming `axonnstage`, `stage.axonn.io`, `axonn` and `axonn.io`

#### Scenario: separate registrable domains do not warn {#deployment/FR-336/S2}
- **GIVEN** the rows of `deployment/FR-335/S2`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it prints no nesting warning

#### Scenario: the admin session cookie is host-only {#deployment/FR-336/S3}
- **GIVEN** an endpoint using the admin kit, configured with `session_options: [domain: ".axonn.io"]`
- **WHEN** an operator signs in
- **THEN** the session cookie's name starts with `__Host-`, and its header holds `Secure` and `Path=/` and no `Domain`

### Requirement: `deployment/FR-337` - a deploy targets one instance

`mix host.deploy`, `mix host.rollback` and `mix host.status` SHALL take `--instance NAME`, a row of the host's allocation, and SHALL act on that row only, under its accounts, paths, slice and lock, leaving every other row's releases and units untouched. Without `--instance` they SHALL act on the row named like the product's release. A name that is no row of the host SHALL be refused before any push, naming the rows there. An `--instance` naming a `production` row SHALL be refused before any push under `GATEHOUSE_ACTOR` `agent` or `runner`, naming `mix host.promote`.

#### Scenario: deploying staging leaves production serving {#deployment/FR-337/S1}
- **GIVEN** the rows of `deployment/FR-334/S1`, both serving
- **WHEN** `mix host.deploy --instance axonnstage --dry-run` runs
- **THEN** the remote command names `/opt/axonnstage`, `/etc/axonnstage` and the `axonnstage` build and cutover accounts, and no path or account of `axonn`

#### Scenario: an unknown instance is refused {#deployment/FR-337/S2}
- **GIVEN** the same host
- **WHEN** `mix host.deploy --instance axonnqa` runs
- **THEN** it raises naming `axonn` and `axonnstage`, and nothing is pushed

#### Scenario: an agent cannot deploy into a production row by name {#deployment/FR-337/S3}
- **GIVEN** the same host and `GATEHOUSE_ACTOR=runner`
- **WHEN** `mix host.deploy --instance axonn` runs
- **THEN** it raises naming `mix host.promote`, and nothing is pushed

### Requirement: `deployment/FR-338` - promotion ships the release staging serves

`mix host.promote --from SOURCE --to TARGET` SHALL read the commit and content digest SOURCE's current slot serves, copy that sealed release into TARGET's releases, and activate it in TARGET by the blue/green cutover with that digest, building nothing. The copy SHALL be refused when its digest differs from SOURCE's, and the cutover's failure SHALL leave TARGET's previous release serving and its rollback available (`deployment/FR-026`). Promoting into a row whose environment is `production` SHALL be refused under `GATEHOUSE_ACTOR` `agent` or `runner`, naming the person's command. SOURCE and TARGET MAY be on different machines; the release then travels over SSH and its digest is checked on arrival.

#### Scenario: production gets staging's digest without a rebuild {#deployment/FR-338/S1}
- **GIVEN** `axonnstage` serving commit C with digest D, and `axonn` serving an older release
- **WHEN** a person runs `mix host.promote --from axonnstage --to axonn`
- **THEN** `axonn` serves C with digest D, no build ran, and `mix host.rollback --instance axonn` returns the older release

#### Scenario: a release that changed in transit is refused {#deployment/FR-338/S2}
- **GIVEN** the copy of C in `axonn`'s releases differs from D
- **WHEN** the promotion activates it
- **THEN** it exits 1 naming both digests, and `axonn` still serves its older release

#### Scenario: an agent cannot promote into production {#deployment/FR-338/S3}
- **GIVEN** `GATEHOUSE_ACTOR=agent`
- **WHEN** `mix host.promote --from axonnstage --to axonn` runs
- **THEN** it raises naming the person's command, and nothing is copied

#### Scenario: promotion across machines checks the digest on arrival {#deployment/FR-338/S4}
- **GIVEN** `axonnstage` on machine M2 and `axonn` on M1, as in `deployment/FR-334/S3`
- **WHEN** a person promotes from `axonnstage` to `axonn`
- **THEN** the release is sent from M2 to M1, and M1 activates it only after its digest equals D

### Requirement: `deployment/FR-339` - a staging instance yields to production

A row whose environment is not `production` SHALL get a release slice with `CPUWeight` and `IOWeight` below the production default and a `MemoryHigh` from its row (default: a quarter of the machine's platform budget), and a `production` row's slice SHALL keep its current settings.

#### Scenario: staging's slice weighs less {#deployment/FR-339/S1}
- **GIVEN** the rows of `deployment/FR-334/S1`
- **WHEN** the confinement role renders the release slices
- **THEN** `axonnstage.slice` has `CPUWeight=20`, `IOWeight=20` and a `MemoryHigh`, and `axonn.slice` has none of the three

### Requirement: `deployment/FR-340` - every instance names its environment

The host SHALL write the row's environment to the release env as `LAGRANGE_ENVIRONMENT` and its row name as `LAGRANGE_INSTANCE`. The release SHALL add the environment to every log line's metadata, to its telemetry's resource attributes and to every operator alert it raises. A non-production row's edge SHALL answer every response with `X-Robots-Tag: noindex, nofollow`, and, when the row sets `basic_auth`, SHALL require it on every name of the row except the on-demand ask and the health path.

#### Scenario: a staging log line and alert name staging {#deployment/FR-340/S1}
- **GIVEN** a release started with `LAGRANGE_ENVIRONMENT=staging`
- **WHEN** it logs a line and raises an operator alert
- **THEN** both carry `environment: staging`

#### Scenario: the staging edge is not indexed and may be locked {#deployment/FR-340/S2}
- **GIVEN** `axonnstage` with `basic_auth` set and `axonn` without it
- **WHEN** the edge is rendered
- **THEN** `axonnstage`'s site sets `X-Robots-Tag` and requires basic auth except on the ask and health paths, and `axonn`'s site sets neither

### Requirement: `deployment/FR-341` - a non-production instance causes no real side effects

A release whose environment is not `production` SHALL fail its boot check, naming the variable, when its payment secret key is live, and SHALL accept the mail sink adapter as its mail adapter, which a `production` release SHALL refuse at its boot check. An instance's restore SHALL read only its own backup repository, with credentials only its own accounts hold.

#### Scenario: staging refuses a live payment key {#deployment/FR-341/S1}
- **GIVEN** a release with `LAGRANGE_ENVIRONMENT=staging` and a secret key starting `sk_live_`
- **WHEN** its boot checks run
- **THEN** the payment check errors naming the key's variable, and with `sk_test_` it passes

#### Scenario: the mail sink passes on staging and fails on production {#deployment/FR-341/S2}
- **GIVEN** a prod build whose mail adapter is the sink
- **WHEN** its boot checks run with `LAGRANGE_ENVIRONMENT=staging`, then with `production`
- **THEN** the mailer check passes the first time and errors the second

#### Scenario: staging cannot restore production's backups {#deployment/FR-341/S3}
- **GIVEN** the rows of `deployment/FR-334/S1` converged
- **WHEN** the generated `axonnstage-restore` and its env files are read
- **THEN** they name only `axonnstage`'s repository and credential files, and `axonnstage`'s accounts cannot read `axonn`'s
