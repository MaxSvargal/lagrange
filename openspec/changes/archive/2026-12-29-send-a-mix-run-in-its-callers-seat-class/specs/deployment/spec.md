## ADDED Requirements

### Requirement: `deployment/FR-2040` - the mix of a loop host asks the class its caller names

The mix of a loop host (`deployment/FR-1676`) SHALL send each run to `lagrange-lane-gate REPO mix:SPEC` with
`--class` set to `LAGRANGE_MIX_CLASS` when it is `main`, `land` or `lane`, and `lane` when it is unset. Another value
SHALL send the run as `lane` and say so once on stderr. `LAGRANGE_MIX_URGENT=1` with the class `land` SHALL add
`--urgent`; with another class it SHALL add nothing.

#### Scenario: a run goes as lane unless its caller names a class {#deployment/FR-2040/S1}
- **GIVEN** a loop host checkout with a check host set
- **WHEN** `mix test` runs with no `LAGRANGE_MIX_CLASS`, then with `LAGRANGE_MIX_CLASS=land LAGRANGE_MIX_URGENT=1`, then with `LAGRANGE_MIX_CLASS=main LAGRANGE_MIX_URGENT=1`
- **THEN** the lane gate is asked `--class=lane`, then `--class=land --urgent`, then `--class=main` with no `--urgent`

### Requirement: `deployment/FR-2041` - the mix of a loop host runs its installs here

The mix of a loop host SHALL run `mix local.hex`, `mix local.rebar`, `mix archive` and every `mix archive.*` task here,
with the real mix, at once, as it runs `mix help`: they install into the account that runs them and compile nothing,
so they never wait for a seat.

#### Scenario: an install never waits for a seat {#deployment/FR-2041/S1}
- **GIVEN** a loop host checkout with a check host set
- **WHEN** `mix local.hex --force`, `mix local.rebar --force` and `mix archive.install x` run
- **THEN** each runs with the real mix here and none reaches the check host
