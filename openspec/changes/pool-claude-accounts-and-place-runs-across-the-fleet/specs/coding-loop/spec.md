## ADDED Requirements

### Requirement: `coding-loop/FR-843` - a harness runs each workspace on its own host

A run's worktree, agent turns and hooks SHALL be on the host of the harness that took the run, and the run row SHALL record that host as `harness_host`. No loop step SHALL mount a worktree from another host or start a turn on another host. A harness SHALL refuse to take a run of a product its fleet row lists in `never:` or does not list in `harness: [products:]`, naming the rule. `mix lagrange.loop status` SHALL print each running run's `harness_host`.

#### Scenario: the run lives where its harness is {#coding-loop/FR-843/S1}
- **GIVEN** a fleet whose row `h2` carries a harness for product `p`, and a run of `p` taken by that harness
- **WHEN** the run's first turn starts
- **THEN** its worktree path is on `h2`, its turn command is the local `lagrange-as` command with no `ssh` prefix, and `status` prints `h2` for the run

#### Scenario: a never product is refused by the harness {#coding-loop/FR-843/S2}
- **GIVEN** a fleet row `dev1` with a harness and `never: ["axonn"]`
- **WHEN** a run of `axonn` is offered to that harness
- **THEN** the harness refuses it and the log names `dev1`, `axonn` and `never:`
