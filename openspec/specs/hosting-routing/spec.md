# hosting-routing Specification

## Purpose
The `Lagrange.Hosting.Routing` domain's subdomain labels, certificate gate and proxy route set.

## Requirements

### Requirement: `routing/FR-034` — the platform's own hostname is authorized for a certificate by configuration, and by nothing else

The on-demand TLS gate MUST authorize the hostname this deployment is
configured to serve itself on, without a `DomainRegistration` for it, and MUST
decide that by comparing the requested name against the configured one alone.

An unconfigured value MUST authorize nothing. A default here would be a
deployment authorizing a request for a name it does not serve.

#### Scenario: the configured platform hostname is authorized {#routing/FR-034/S1}

- **WHEN** the gate is asked about the hostname this deployment is configured
  to serve the platform on
- **THEN** it authorizes
- **AND** it does so with no `DomainRegistration` for that hostname

#### Scenario: nothing else rides on the branch {#routing/FR-034/S2}

- **WHEN** the gate is asked about a subdomain of that hostname, a name that
  merely ends with it, or a lookalike differing by one character
- **THEN** each is refused

#### Scenario: an unconfigured platform hostname authorizes nothing {#routing/FR-034/S3}

- **WHEN** no platform hostname is configured
- **THEN** the gate authorizes no hostname through this branch

### Requirement: `routing/FR-040` — a project holds one subdomain label, allocated once, and its name does not move it

A project SHALL hold at most one platform subdomain label. The label is chosen
the first time an address is needed for any of that project's environments, and
every later environment of the same project SHALL be addressed from the same
label. Allocating for a project that already holds one SHALL return the held
label rather than choosing again.

The label SHALL NOT change when the project is renamed. The address is what a
builder shares, and a name that follows the project's title is a link that
breaks on a typo correction.

#### Scenario: a project's second environment reuses its label {#routing/FR-040/S1}

- **WHEN** an address is allocated for a project that already holds a label
- **THEN** the held label is returned
- **AND** no second label is recorded for that project

#### Scenario: a rename leaves every address where it was {#routing/FR-040/S2}

- **WHEN** a project whose environments are addressed on its label is renamed
- **THEN** every one of its environments still answers on the same hostnames
- **AND** the label recorded for the project is unchanged

### Requirement: `routing/FR-041` — allocation is total, and the race is settled by the index rather than by looking first

Allocating a label SHALL succeed for every project. The candidate walk SHALL be
bounded, and its final candidate SHALL be one that cannot already be taken, so
that no input and no state of the namespace produces a project without an
address.

Two allocations racing on the same candidate SHALL be settled by the uniqueness
of the stored label. The loser SHALL continue its walk. It MUST NOT raise, and
it MUST NOT be returned a label another project holds.

#### Scenario: every project name yields a label {#routing/FR-041/S1}

- **WHEN** a label is allocated for a project, for any project name whatsoever
  including one that reduces to nothing
- **THEN** a label is returned
- **AND** it is a valid DNS label on the configured base domain

#### Scenario: two projects allocating the same first choice at once get two labels {#routing/FR-041/S2}

- **WHEN** two projects with the same name allocate concurrently
- **THEN** both allocations complete
- **AND** the two labels differ
- **AND** neither allocation raised

### Requirement: `routing/FR-042` — distinct labels never produce a shared hostname

A label SHALL determine one hostname per environment purpose, and the mapping
from labels to the set of hostnames they can produce SHALL be injective: two
distinct labels SHALL NOT be able to produce the same hostname for any purpose.

A label SHALL therefore be refused at allocation when its own shape could be
read as another label's qualified form. Both qualified forms are trailing, so
both bans are trailing: a label SHALL NOT end with the staging qualifier, and it
SHALL NOT end with a hyphen followed by exactly the number of hexadecimal
characters a development address appends. Uniqueness over labels is then
uniqueness over hostnames.

#### Scenario: no two claimable labels share a hostname {#routing/FR-042/S1}

- **WHEN** any two distinct claimable labels are compared across every
  environment purpose
- **THEN** no hostname produced by one equals a hostname produced by the other

### Requirement: `routing/FR-043` — a reserved or taken label is walked past, never failed on

A candidate label that is reserved for the platform, or already held by another
project, SHALL cause the allocation to continue to the next candidate. It SHALL
NOT cause the allocation to fail.

The reserved set keeps a tenant from holding a hostname the platform's own
operators would read as theirs. It SHALL cover the hostnames the platform serves
or would plausibly serve itself, and SHALL include the prefix the platform's own
frame origins are built on, so that no allocated label can be confused for one.

#### Scenario: a project named after a reserved word still gets an address {#routing/FR-043/S1}

- **WHEN** a label is allocated for a project whose name reduces to a reserved
  label
- **THEN** an address is returned
- **AND** it is not the reserved label
- **AND** the same holds when the first candidate is merely held by another
  project

### Requirement: `routing/FR-047` — a label is readable for a project named in any script, and is never derived from anything but the project's name

A label SHALL be derived from the project's name by transliteration, so that a
name written in a non-Latin script produces a pronounceable label rather than a
placeholder.

A label SHALL be derived from the project's name alone. It MUST NOT incorporate
the tenant's or the organization's name, and it MUST NOT incorporate anything
from inside the project.

#### Scenario: a project named in a non-Latin script gets a readable label {#routing/FR-047/S1}

- **WHEN** a label is allocated for a project whose name contains no Latin
  characters
- **THEN** the label is a transliteration of that name
- **AND** it is not a placeholder standing in for a name that was dropped

### Requirement: `routing/FR-049` — a reconcile pass replaces the platform's route set in one step, and leaves exactly the current set

A reconcile pass SHALL leave the proxy routing exactly the hostnames the route
source emits, each to the upstream it emits. A hostname the source no longer
emits SHALL have no route after the pass. This applies to routes a previous
release installed one hostname at a time as well.

A pass SHALL change the platform's routes in one proxy configuration write when
the proxy already holds the platform's routes. There SHALL be no moment during a
pass at which a hostname that is routed before and after the pass has no route.

A pass SHALL NOT change, reorder or remove any route the platform did not
install, such as the static configuration's own routes and its catch-all. The
platform's routes SHALL sit before the catch-all, so they are reached.

A running pass SHALL NOT stop the reconciler from accepting further requests.
Requests that arrive while a pass runs SHALL be answered by one following pass
that reads the source after they arrived. A source that cannot be read ends the
pass with nothing written.

#### Scenario: a pass leaves exactly the source's routes {#routing/FR-049/S1}

- **WHEN** the source stops emitting one hostname, changes another's upstream and adds a third, and a pass runs
- **THEN** the proxy routes exactly the source's hostnames, each to the source's upstream
- **AND** a pass after the proxy lost its runtime routes restores them

#### Scenario: no hostname kept across a pass is ever unrouted {#routing/FR-049/S2}

- **WHEN** a pass runs while the proxy already holds the platform's routes
- **THEN** after every configuration write the pass makes, every hostname routed before and after the pass is routed
- **AND** the pass makes one configuration write, however many hostnames there are

#### Scenario: routes the platform did not install are untouched {#routing/FR-049/S3}

- **WHEN** a pass runs against a proxy whose static configuration holds its own routes and a catch-all
- **THEN** those routes are unchanged and in their order after the platform's routes
- **AND** a per-hostname route an older release installed is gone after the pass

### Requirement: `routing/FR-059` — a seen hostname untouched past a certificate's life is forgotten

Each check of a seen hostname SHALL mark it touched in the current window.
The pacing sweep SHALL remove a seen hostname untouched for longer than a
certificate lives (100 days by default), so the table holds the hostnames in
use, not every hostname ever issued.

#### Scenario: an untouched seen hostname is swept {#routing/FR-059/S1}
- **WHEN** one seen hostname was last touched 101 days ago and another now
- **THEN** the sweep removes the first and keeps the second

### Requirement: `routing/FR-060` — a route change the platform made does not cost the idle sweep a pass

The platform SHALL NOT write a route set to the proxy that equals the one the proxy already holds. Before it writes a changed set, it SHALL complete a request-activity pass, and once the write succeeds that pass SHALL be the last one before a reload. The first pass after it SHALL count every request the proxy reports as served since that reload, and SHALL be authoritative. A counter that went down with no such pass before it SHALL keep the pass non-authoritative, and so SHALL a write that failed.

#### Scenario: a host served after a route change is recorded {#routing/FR-060/S1}

- **WHEN** an authoritative pass has counted a host, the platform writes a changed route set, the proxy resets its counters, and the host serves requests
- **THEN** the next pass is authoritative
- **AND** it records the host's sandbox as requested

#### Scenario: a host not served since the route change is not recorded {#routing/FR-060/S2}

- **WHEN** the platform writes a changed route set and, since the reload, only another host has served requests
- **THEN** the next pass is authoritative
- **AND** it records no request for the first host's sandbox

#### Scenario: a reset the platform did not cause still holds the sweep {#routing/FR-060/S3}

- **WHEN** a host's counter goes down with no route write before it
- **THEN** the next pass is not authoritative and records nothing

#### Scenario: an unchanged route set is not written {#routing/FR-060/S4}

- **WHEN** the platform reconciles a route set equal to the one the proxy holds
- **THEN** it sends the proxy no configuration write

### Requirement: `routing/FR-051` — a proxy that has served nothing since its last reload is a quiet pass, not a failed one

A request-activity pass that reads a well-formed metrics body carrying no
per-host request metric at all SHALL complete, and SHALL NOT be retried or
reported as a failure. The proxy registers that metric on the first request it
serves after a configuration reload, so its absence is the ordinary state of a
deployment nobody has requested since the last route change. The platform
SHALL log it at debug level only.

Such a pass SHALL record no request activity and SHALL NOT be authoritative:
the idle sweep MUST NOT stop a sandbox on its strength, because absence says
nothing about requests served before the reload. The exception is a quiet pass
that follows the last pass before a reload the platform made
(`routing/FR-060`): it SHALL be authoritative, since nothing has been served
since a reset whose baseline is known.

A body that does not parse, a metric without its host label, and an
unreachable proxy stay failed observations.

#### Scenario: a quiet proxy completes the pass rather than failing it {#routing/FR-051/S1}

- **WHEN** the proxy's metrics body carries other metric families and no
  per-host request metric
- **THEN** the request-activity pass completes successfully

#### Scenario: the quiet pass writes no activity and does not license the idle sweep {#routing/FR-051/S2}

- **WHEN** the proxy's metrics body carries no per-host request metric
- **AND** the request-activity pass completes
- **THEN** the most recent completed pass records no hostnames
- **AND** it is not authoritative

#### Scenario: a quiet pass after the platform's own route change is authoritative {#routing/FR-051/S3}

- **WHEN** the platform writes a changed route set and the proxy has served nothing since
- **THEN** the next pass records no hostnames
- **AND** it is authoritative

### Requirement: `routing/FR-061` — the reconciler's last pass can be read without waiting for one

The platform SHALL answer, without starting or waiting for a pass, whether the reconciler's last finished pass wrote the route set, when it finished, and when the current run of failed passes began. A node that runs no reconciler SHALL answer that it has none, and the question SHALL NOT raise or exit.

#### Scenario: failures keep the time they began {#routing/FR-061/S1}

- **WHEN** two passes in a row fail
- **THEN** the answer names the second pass's failure and its finish time
- **AND** the failures began when the first pass finished

#### Scenario: a pass that succeeds ends the run of failures {#routing/FR-061/S2}

- **WHEN** a pass succeeds after a failed one
- **THEN** the answer names a successful pass and no time at which failures began

#### Scenario: no reconciler on the node {#routing/FR-061/S3}

- **WHEN** a caller asks on a node where no reconciler runs
- **THEN** the answer is that there is no reconciler
