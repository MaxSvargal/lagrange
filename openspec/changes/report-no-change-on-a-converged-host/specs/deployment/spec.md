## ADDED Requirements

### Requirement: `deployment/FR-414` - a converge of a converged host reports no change

A `mix host.converge` of a loop host that the previous converge left in the
declared state, with no edit of the declaration between them, SHALL report
`changed=0`. In the `loop_host` role the retire task SHALL count a unit of a
retired account only when it is enabled by a link or active, never when it
is static; the plugin task SHALL report a change only when the recorded
marketplace or plugin entry differs after its `claude plugin` call; and the
sharing task SHALL treat an entry as unshared only when its group is not the loop group, its group lacks a bit its owner has, or it is a directory without set-group-ID, so a read-only entry that its group can read is shared, and SHALL report every repair as a change.

#### Scenario: a retired account with a static unit is not retired again {#deployment/FR-414/S1}
- **GIVEN** a retired account whose `lagrange-green.service` is static and whose other units are disabled and stopped
- **WHEN** the loop play converges
- **THEN** the retire task reports `ok`, and no `systemctl disable` or `stop` runs

#### Scenario: an update that moves nothing is not a change {#deployment/FR-414/S2}
- **GIVEN** an installed plugin recorded at a commit other than the checkout's, and a `claude plugin update` that leaves the record as it was
- **WHEN** the loop play converges
- **THEN** the plugin task reports `ok`

#### Scenario: a read-only entry is shared and a missing owner bit is a change {#deployment/FR-414/S3}
- **GIVEN** a converged host with shared checkouts, a file of mode `0444` owned by the account below the checkout, then a file of mode `0644` owned by the account
- **WHEN** the loop play converges after each
- **THEN** the `0444` file stays `0444` and the sharing task reports `ok`, the `0644` file becomes `0664` and the sharing task reports `changed`
