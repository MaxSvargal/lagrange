## ADDED Requirements

### Requirement: `coding-loop/FR-1908` - the health pass's disk floor is a switch

`mix lagrange.loop health` SHALL take `--disk-floor PERCENT` and raise `disk:PATH` for each path of `--disk` with less than that share free, naming the floor; without the switch the floor of `coding-loop/FR-1659` (10%) holds. The loop_host role SHALL pass `lagrange_health_disk_floor`, default 20, so an alert opens while the hourly disk keeper (`deployment/FR-1673`) and the worktree sweep still have room to work.

#### Scenario: the floor moves {#coding-loop/FR-1908/S1}
- **GIVEN** a path with 15% free
- **WHEN** the health pass runs with the default limits and then with a floor of 20
- **THEN** the first pass finds no `disk:` for it and the second finds one naming 15.0% free and the floor of 20%
