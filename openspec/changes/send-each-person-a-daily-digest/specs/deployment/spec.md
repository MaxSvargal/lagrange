## ADDED Requirements

### Requirement: `deployment/FR-246` - the host sends each person one digest a day across its tenants

With `lagrange_digest: {at: "HH:MM", command: PATH}` in the host
repository, the host's converge SHALL install a timer that runs, once a
day at `at` in the host's local time and then every 15 minutes three
more times, a collector that, for each account listed in any tenant's
rights file (`deployment/FR-244`) and not yet sent that day, builds one
message with a section per tenant whose rights file lists the account,
in tenant order. Each section SHALL be that tenant's
`digest --person ACCOUNT --json` (`coding-loop/FR-178`), run through
the tenant's entry script as its loop account; the collector SHALL NOT
read any tenant's run events or database itself. Empty sections SHALL
be left out, and a message with no section SHALL NOT be sent. A tenant
whose section cannot be built SHALL appear as a section naming the
failure. The collector SHALL run `command` once per person, as an
unprivileged account, with the person's account, name and email from
the rights file and the sections as JSON on its standard input. When it
exits 0 the collector SHALL mark the person sent for the day and run
`digest --person ACCOUNT --sent UNTIL` (`coding-loop/FR-179`) in each
tenant whose built section went out; when it fails, nothing SHALL be
marked and the person SHALL be tried at the timer's later runs that
day. With no `lagrange_digest` the host SHALL send nothing.

#### Scenario: one message across two tenants {#deployment/FR-246/S1}
- **GIVEN** tenants `shop` and `blog`, `ana` listed in both rights files and `ivan` in `blog`'s only, a non-empty day for each, and `lagrange_digest: {at: "09:00", command: CMD}`
- **WHEN** the timer fires at 09:00
- **THEN** `CMD` ran once for `ana` with a `shop` section and then a `blog` section and once for `ivan` with a `blog` section only, each section was built as its tenant's loop account, and each tenant's run events record the send for each person in its sections

#### Scenario: a later run does not repeat it {#deployment/FR-246/S2}
- **GIVEN** the messages of S1 sent
- **WHEN** the timer fires again at 09:15, and the host restarts and the timer fires at 09:30
- **THEN** `CMD` does not run again that day

#### Scenario: quiet tenants are left out {#deployment/FR-246/S3}
- **GIVEN** `ana`'s `shop` section empty and her `blog` section not, and `ivan`'s `blog` section empty
- **WHEN** the timer fires at 09:00
- **THEN** `ana`'s message holds only `blog`, `CMD` does not run for `ivan`, and `ana`'s next `shop` section starts where her last sent one ended

#### Scenario: the command fails {#deployment/FR-246/S4}
- **GIVEN** a `CMD` that exits 1 for `ana`
- **WHEN** the timer fires at 09:00 and at its three later runs
- **THEN** `CMD` ran four times for `ana` that day, no tenant recorded her send, and `ivan`'s message went out at 09:00

#### Scenario: one tenant's loop is down {#deployment/FR-246/S5}
- **GIVEN** the tenants of S1 with `shop`'s loop unable to answer
- **WHEN** the timer fires at 09:00
- **THEN** `ana`'s message holds a `shop` section naming the failure and her `blog` section, and only `blog` records her send
