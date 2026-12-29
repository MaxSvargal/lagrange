## ADDED Requirements

### Requirement: `coding-loop/FR-12420` - the stamp check and the self converge read one list of paths

The stamp check of `coding-loop/FR-2134` SHALL take the paths whose change makes a stamp old from `packages/lagrange_host/priv/ansible/converge.paths` of the Lagrange checkout, the file the self converge of `deployment/FR-12260` reads. Without that file every stamp older than the pin SHALL stay a finding.

#### Scenario: a path the list gains {#coding-loop/FR-12420/S1}
- **GIVEN** a stamp behind the pin by one commit that changes a file no role holds
- **WHEN** `converge.paths` names that file and the health pass runs
- **THEN** it finds `delivery:stamp:HOST`
