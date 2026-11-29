## ADDED Requirements

### Requirement: `deployment/FR-1621` - a Linux local-play seat judges the converge idempotence

A check host that serves the lane gate SHALL offer at least one seat that runs `:local_play` files in a Linux container carrying no `host-converged` marker, and the seat report SHALL say `local_play: yes` for it and `local_play: no` for every seat of a converged host. The affected step of `coding-loop/FR-1637` SHALL send `:local_play` files only to a seat that says `yes`.

#### Scenario: the container seat says yes and a converged seat says no {#deployment/FR-1621/S1}
- **GIVEN** a stub host with two seats, one a container without the marker file and one with the marker file
- **WHEN** the seat report runs
- **THEN** it says `local_play: yes` for the first and `local_play: no` for the second

#### Scenario: a local_play file goes only to the yes seat {#deployment/FR-1621/S2}
- **GIVEN** the same seats and a lane diff holding a `:local_play` file
- **WHEN** the lane gate runs `precommit-step:affected`
- **THEN** the file runs on the container seat and the converged seat runs no `:local_play` file
