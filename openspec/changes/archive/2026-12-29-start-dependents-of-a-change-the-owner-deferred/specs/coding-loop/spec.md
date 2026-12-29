## ADDED Requirements

### Requirement: `coding-loop/FR-10464` - the watch records a dependent that starts without a deferred change, once

On each tick the watch SHALL keep one inbox item, addressed to the orchestrator and keyed `starts_without:CHANGE`, for each change whose roadmap row gives a dependency under a scope deferral (`verification/FR-10634`), its reason "starts without X: X deferred by the owner, HOLD" for each such dependency, and SHALL close the item once the row gives none (`coding-loop/FR-10010`).

#### Scenario: one item per dependent {#coding-loop/FR-10464/S1}
- **GIVEN** rows where `reports` starts without `goldens` and `ledger` starts without nothing
- **WHEN** two ticks record them, then a tick where `reports` starts without nothing
- **THEN** after the two ticks one open item names `reports` with "starts without goldens: goldens deferred by the owner, ..." and after the third none is open
