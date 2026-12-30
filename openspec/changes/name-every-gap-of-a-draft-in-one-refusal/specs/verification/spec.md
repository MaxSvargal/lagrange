## ADDED Requirements

### Requirement: `verification/FR-12275` - one refusal of an approval names every gap of the draft

`mix gatehouse.openspec.approve` SHALL check a change's metric, contract, proposed contract and forward review together and refuse with the findings of all of them, one `Gatehouse.Refusal` key per gap. A draft without its metric SHALL keep its files as `verification/FR-1380` sets, so no contract is derived into it.

#### Scenario: three gaps, one refusal {#verification/FR-12275/S1}
- **GIVEN** a draft with no `metric:` line, a proposed contract that lists a scenario its spec does not hold, and no forward review
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** the one refusal names all three with their fixes

#### Scenario: a missing contract beside a missing metric {#verification/FR-12275/S2}
- **GIVEN** a draft with tasks, no `metric:` line, no contract and no forward review
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** the refusal names all three, and no file of the draft has changed
