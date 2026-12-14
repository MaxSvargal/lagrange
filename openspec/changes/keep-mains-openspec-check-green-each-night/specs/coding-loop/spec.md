## ADDED Requirements

### Requirement: `coding-loop/FR-2172` - main's openspec.check is run each night and its repairable findings get a draft

`mix lagrange.loop openspec_check` SHALL run `mix openspec.check --all`
in its checkout at the server's `main` tip, and the nightly unit of
`deployment/FR-431` SHALL run it after `deps_drift` for each repository
it serves. When the check fails, it SHALL open one inbox item keyed
`openspec-check:REPO` naming each failing step and the log; the key
SHALL keep a later night from opening a second one, and a passing night
SHALL resolve it. When a finding is an expired debt row or a dead
citation, it SHALL open the draft change `repair-mains-openspec-check`
(`origin: agent`, `## Evidence` listing each such finding with the date)
on a lane from the `main` tip and push the lane's branch to the server;
when the server already holds that draft open, it SHALL add only the
findings its `## Evidence` lacks. Other failing steps SHALL get the
inbox item only.

#### Scenario: an expired debt row opens a draft and one item {#coding-loop/FR-2172/S1}
- **GIVEN** a stand-in check that fails with an expired debt row `cap/FR-1/S3` and no open `repair-mains-openspec-check` on the server
- **WHEN** `openspec_check` runs
- **THEN** one inbox item `openspec-check:REPO` is open, and a lane branch on the server holds `repair-mains-openspec-check` whose `## Evidence` names `cap/FR-1/S3`

#### Scenario: a second night adds only the new finding {#coding-loop/FR-2172/S2}
- **GIVEN** the draft of S1 open on the server and a stand-in check failing with `cap/FR-1/S3` and a dead citation in change `y`
- **WHEN** `openspec_check` runs
- **THEN** the draft's `## Evidence` names both, `cap/FR-1/S3` once, and there is still one open item

#### Scenario: a passing night resolves the item {#coding-loop/FR-2172/S3}
- **GIVEN** the open item of S1 and a stand-in check that passes
- **WHEN** `openspec_check` runs
- **THEN** the item is resolved and no lane is opened

#### Scenario: another failing step gets the item and no draft {#coding-loop/FR-2172/S4}
- **GIVEN** a stand-in check failing only in a step that is neither the debt nor the citation step
- **WHEN** `openspec_check` runs
- **THEN** the item names that step and no lane is opened
