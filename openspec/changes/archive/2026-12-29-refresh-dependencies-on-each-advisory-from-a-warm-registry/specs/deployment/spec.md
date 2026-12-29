## ADDED Requirements

### Requirement: `deployment/FR-432` - the loop host keeps a warm Hex cache and resolves offline from it

The `loop_host` role SHALL keep one Hex cache per host in
`lagrange_hex_cache_dir`, set as `HEX_HOME` for every loop account, filled
by a timer on `lagrange_hex_cache_schedule` (default every 6 hours) and
after each landing that changes a tracked lock, with the registry and
every package the tracked locks of the served repositories name. A
`mix deps.get` the host runs SHALL be retried once with `HEX_OFFLINE=1`
when it fails on the network within 30 seconds, recording
`deps_offline_fallback`; a package missing from the cache SHALL still
fail, naming it.

#### Scenario: hex.pm does not answer {#deployment/FR-432/S1}
- **GIVEN** a converged host whose cache holds every package of a repository's lock, and the Hex API address unreachable
- **WHEN** a lane gate runs `mix deps.get` for that repository
- **THEN** the fetch succeeds from the cache and one `deps_offline_fallback` event is recorded

#### Scenario: the role installs the cache {#deployment/FR-432/S2}
- **GIVEN** a loop host inventory with two served repositories
- **WHEN** the role is converged in check mode
- **THEN** it renders the cache directory, the timer on the default schedule, the service that fetches both repositories' locks, and `HEX_HOME` in each loop account's environment
