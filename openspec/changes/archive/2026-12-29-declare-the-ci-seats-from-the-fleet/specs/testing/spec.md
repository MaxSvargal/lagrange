## ADDED Requirements

### Requirement: `testing/FR-2075` - CI seats come from the fleet's check hosts

`Remote.ci_seats/1` SHALL, when a fleet file declares the repository, return the seats of the fleet's check hosts in the fleet's order, and `ci: [seats:]` SHALL only override a seat's options. It SHALL refuse a seat whose host the fleet does not list, naming the host, and SHALL report a seat unfit when its host cannot fetch the repository's dependencies, before any run is sent there.

#### Scenario: the CI host is a seat, dev1 is not {#testing/FR-2075/S1}
- **GIVEN** a fleet listing check host `ci` and a `.gatehouse.exs` whose `ci: [seats:]` names `dev1`
- **WHEN** `ci_seats/1` runs
- **THEN** it returns `ci` and refuses `dev1`, naming it

#### Scenario: a seat that cannot fetch deps is unfit {#testing/FR-2075/S2}
- **GIVEN** a seat whose dependency fetch fails
- **WHEN** the seat check runs
- **THEN** the seat is reported unfit with the fetch error and no run is sent to it
