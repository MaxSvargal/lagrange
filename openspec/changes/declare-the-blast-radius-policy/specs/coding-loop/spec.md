## ADDED Requirements

### Requirement: `coding-loop/FR-538` - the blast radius policy is declared in one place

`Gatehouse.OpenSpec.Radius.policy/1` SHALL return, for each of
`contained`, `coupled` and `critical`, its finish step ids, its review
separation, its approver and its acceptor, from `openspec: [radius:
[...]]` merged over the defaults: `critical` with `finish: [:mutate]`,
`approve: :person` and `accept: :person`; `contained` and `coupled` with
`finish: []`, `approve: :orchestrator` and `accept: :runner`; every
radius with `review: :other_model`. Loading the settings SHALL fail
naming the key when a radius or field is unknown, a step id resolves to
no step, `review:` is not `:other_model`, or `critical`'s approver or
acceptor is not `:person`. Loading the loop's settings SHALL fail on a
`loop: [finish: [<radius>:]]` key, naming `openspec: [radius:
[<radius>: [finish:]]]`, and SHALL keep `loop: [finish: [shape:]]`. The
policy SHALL contribute one rule per radius to the rule registry, whose
points name its readers.

#### Scenario: the defaults {#coding-loop/FR-538/S1}
- **GIVEN** a fixture project with no `openspec: [radius:]` key
- **WHEN** `Gatehouse.OpenSpec.Radius.policy/1` is read and `mix gatehouse.rules` runs
- **THEN** `critical` holds `finish: [:mutate]`, `approve: :person` and `accept: :person`, `coupled` holds `finish: []`, `approve: :orchestrator` and `accept: :runner`, and the listing holds one rule per radius

#### Scenario: critical cannot be lowered {#coding-loop/FR-538/S2}
- **GIVEN** `openspec: [radius: [critical: [approve: :orchestrator]]]`
- **WHEN** the settings load
- **THEN** loading fails naming `openspec: [radius: [critical: [approve:]]]` and `:person`

#### Scenario: the old finish key {#coding-loop/FR-538/S3}
- **GIVEN** `loop: [finish: [critical: ["mix gatehouse.mutate"]]]`
- **WHEN** the loop's settings load
- **THEN** loading fails naming `loop: [finish: [critical:]]` and `openspec: [radius: [critical: [finish:]]]`, and `loop: [finish: [shape: ["true"]]]` alone loads

#### Scenario: an unknown step id {#coding-loop/FR-538/S4}
- **GIVEN** `openspec: [radius: [coupled: [finish: [:no_such_step]]]]`
- **WHEN** the settings load
- **THEN** loading fails naming `coupled`, `:no_such_step` and `openspec: [radius:]`

### Requirement: `coding-loop/FR-539` - finish steps are named by id

When every task of a change has converged, the runner SHALL run, before
the reviewer, the command each finish step id of the change's radius
resolves to: `:mutate` to the `openspec: [mutate:]` command, any other
id to `mix gatehouse.step <id>`. A failing step's finding SHALL name the
radius, the step id and the command's exit status. Before the first
coder turn, preflight SHALL refuse a change whose radius names `:mutate`
while `openspec: [mutate:]` is empty, naming the radius, `openspec:
[radius:]`, `openspec: [mutate:]` and the step id. No reader SHALL
decide by matching text inside a finish command.

#### Scenario: a critical change runs its mutation step {#coding-loop/FR-539/S1}
- **GIVEN** a fixture critical change whose tasks converged, and `openspec: [mutate: "sh -c 'echo mutated > mutate.out'"]`
- **WHEN** the runner settles the change
- **THEN** `mutate.out` holds `mutated` before the reviewer starts

#### Scenario: no mutation command {#coding-loop/FR-539/S2}
- **GIVEN** a fixture critical change and `openspec: [mutate: ""]`
- **WHEN** a person runs the change
- **THEN** preflight refuses naming `critical`, `openspec: [radius:]`, `openspec: [mutate:]` and `:mutate`, and no coder turn ran

#### Scenario: a failing step names itself {#coding-loop/FR-539/S3}
- **GIVEN** a fixture coupled change, `openspec: [radius: [coupled: [finish: [:fixture_red]]]]` and a fixture step `fixture_red` that exits 1
- **WHEN** the runner settles the change
- **THEN** the finding names `coupled`, `fixture_red` and the exit status 1, and no reviewer starts

### Requirement: `coding-loop/FR-540` - approval, acceptance and review read the policy

`Gatehouse.OpenSpec.Escalation` and the steward's deny SHALL refuse an
orchestrator approval of a change whose radius's approver is `:person`,
naming the radius and `openspec: [radius:]`. The watch SHALL open the
person inbox item `archive:<radius>:<change>` for a finished change
whose radius's acceptor is `:person`, and the runner SHALL leave that
change unarchived. The loop's settings load SHALL apply the model
separation of `coding-loop/FR-022` to each radius whose `review:` is
`:other_model`. The `radius_literals` check SHALL fail naming the file
and line of any comparison of a radius to a literal in `lib/` of
`gatehouse_openspec` or `lagrange_loop` outside
`Gatehouse.OpenSpec.Radius` and the parse of `blast_radius:`.

#### Scenario: a product raises coupled to the person {#coding-loop/FR-540/S1}
- **GIVEN** `openspec: [radius: [coupled: [approve: :person]]]` and a fixture coupled change
- **WHEN** `mix gatehouse.openspec.approve <change> --by orchestrator --check` runs
- **THEN** it reports the person's to decide, naming `coupled` and `openspec: [radius:]`

#### Scenario: person acceptance for a coupled radius {#coding-loop/FR-540/S2}
- **GIVEN** `openspec: [radius: [coupled: [accept: :person]]]` and a finished approved coupled change `x`
- **WHEN** the watch runs one cycle
- **THEN** the person inbox holds `archive:coupled:x` and `x` is not archived

#### Scenario: a literal decision fails the check {#coding-loop/FR-540/S3}
- **GIVEN** a fixture module under `lib/` holding `if radius == "critical", do: :person`
- **WHEN** the `radius_literals` check runs
- **THEN** it fails naming the file and the line
