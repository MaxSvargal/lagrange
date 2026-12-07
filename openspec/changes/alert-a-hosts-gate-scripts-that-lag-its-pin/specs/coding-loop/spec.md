## ADDED Requirements

### Requirement: `coding-loop/FR-2134` - the health pass alerts on a host whose lane-gate stamp lags the host repository's pin

The health pass (`coding-loop/FR-1616`) SHALL read the lane-gate stamp of `deployment/FR-1603` of its own host from the
stamp file, and of each check host it gates on from the stamp the `lagrange-lane-gate` usage line names. It SHALL read
the pin from the `lagrange` entry of the `mix.lock` of the repository the `health: [host_repo:]` setting names, else
from the `commit` line of the host's source record. For each host whose stamp is missing, unknown to the Lagrange
checkout, or lacks the pin, for longer than `stamp_lag_hours` (1) since the committer time of the host repository's
newest commit that changed that pin (else the source record's modification time), it SHALL find
`delivery:stamp:HOST` naming the host, the stamp, the pin, the age and `mix host.converge --tags lane_gate`, as one
alert item of `coding-loop/FR-1617`, closed once the stamp holds the pin. A host that does not answer SHALL be logged as
unknown and SHALL give the finding, with the stamp `unknown`, only on its third pass in a row unread.

#### Scenario: a stale stamp past the bound is one alert {#coding-loop/FR-2134/S1}
- **GIVEN** a fixture host repository whose pin moved to commit P 90 minutes ago and a local stamp at commit S, an ancestor of P
- **WHEN** the health pass runs
- **THEN** it opens one `delivery:stamp:HOST` alert naming the host, S, P and the age, and the next pass with the stamp at P closes it

#### Scenario: a recent move or a current stamp gives nothing {#coding-loop/FR-2134/S2}
- **GIVEN** the fixture of S1 with the pin moved 30 minutes ago, and then with the stamp at P
- **WHEN** the health pass runs each time
- **THEN** it finds no `delivery:stamp:` finding

#### Scenario: a check host is read through its usage {#coding-loop/FR-2134/S3}
- **GIVEN** a check host whose `lagrange-lane-gate` usage names `scripts of lagrange S`, and a second that does not answer
- **WHEN** the health pass runs three times past the bound
- **THEN** the first host has an alert from the first pass, and the second only from the third, with the stamp `unknown`

#### Scenario: no host repository falls back to the source record {#coding-loop/FR-2134/S4}
- **GIVEN** no `host_repo:` setting and a source record naming P, written 2 hours ago, and a stamp at S
- **WHEN** the health pass runs
- **THEN** it finds `delivery:stamp:HOST` naming S and P
