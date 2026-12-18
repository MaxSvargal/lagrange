## ADDED Requirements

### Requirement: `coding-loop/FR-10176` - a start refused for a gone change ends its work at once

When a start is refused and a change it names is not in the base tree, the runner SHALL withdraw the change's waiting runs with the reason `its change no longer exists` and close its open items. The watch SHALL hold such a change with no retry time while it is absent from the commit it reads; a refusal of a change that exists keeps its backoff.

#### Scenario: a gone change's runs and items end and it is not retried {#coding-loop/FR-10176/S1}
- **GIVEN** waiting runs and open items of a change `gone` absent from the base and of a change `c` present
- **WHEN** a start of `gone` is refused, and the watch reads the same commit 30 days later
- **THEN** the run of `gone` is withdrawn and its item closed, `c`'s run and item stay, `gone` is held with no retry time, and a refused start of `c` is not held past its backoff
