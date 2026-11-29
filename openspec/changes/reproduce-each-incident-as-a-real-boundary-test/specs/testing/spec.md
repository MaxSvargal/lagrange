## ADDED Requirements

### Requirement: `testing/FR-1617` - an incident fix is caught by a test that drives the real boundary

A change whose `proposal.md` has a `## Incident` section SHALL name in it the date, the host, the symptom, the boundary crossed (one of `mix`, `git`, `files`, `postgres`, `process`) and the path of the captured state. At least one behaviour task of the change SHALL have a `Caught-by:` test file tagged `real_boundary: BOUNDARY` with that boundary. For `mix`, that file SHALL NOT pass a `cmd:` or `run:` option and SHALL NOT write an executable named `mix`. For `git`, it SHALL NOT pass a `git:` option. The tick check SHALL refuse the tick of the last behaviour task of such a change while no task meets this, naming the boundary and the offending line. `mix test.affected` and the lane gate SHALL NOT exclude a test tagged `real_boundary`.

#### Scenario: an incident fix caught only by a stand-in {#testing/FR-1617/S1}
- **GIVEN** a fixture change with `## Incident` naming boundary `mix`, whose only behaviour task's `Caught-by:` file passes `cmd: mix(self())` and has no `real_boundary` tag
- **WHEN** the tick check reads the tick of that task
- **THEN** it refuses it, naming boundary `mix`, the missing tag and the `cmd:` line

#### Scenario: a tagged test that still replaces the tool {#testing/FR-1617/S2}
- **GIVEN** the same change whose `Caught-by:` file is tagged `real_boundary: :mix` but writes an executable `mix` with `File.chmod!`
- **WHEN** the tick check reads the tick
- **THEN** it refuses it, naming the `File.chmod!` line

#### Scenario: a real-boundary test is accepted and never selected away {#testing/FR-1617/S3}
- **GIVEN** the same change whose `Caught-by:` file is tagged `real_boundary: :mix` and runs `System.cmd("mix", ...)`
- **WHEN** the tick check reads the tick, and `mix test.affected --dry-run` selects for a diff touching its package
- **THEN** the tick is accepted, and the selection holds the file

### Requirement: `testing/FR-1618` - the warm seed's layout and reuse are proved with real Mix

`packages/lagrange_loop/test/lagrange/loop/warm_real_mix_test.exs`, tagged `real_boundary: :mix`, SHALL build in a temporary directory a Mix project with a root app, a directory `deps/fw` whose `packages/a` and `packages/b` are path dependencies of the root, and a plain dependency `deps/c`. It SHALL compile the project with real `mix` under `MIX_ENV=test`, fill a seed from it with `Lagrange.Loop.Warm.fill/4`, seed a slot at a different absolute path with `Lagrange.Loop.Warm.seed_slot/4`, and run real `mix compile` in the slot. The seed's kept apps SHALL equal the golden file `warm_seed_layout.golden` beside the test. The slot's compile SHALL print no `Compiling` line for `a`, `b` or `c` and SHALL leave the mtime of each of their beams unchanged.

#### Scenario: a seed keeps path dependencies under a git-like dependency {#testing/FR-1618/S1}
- **GIVEN** the scratch project compiled with real `mix`
- **WHEN** the seed is filled
- **THEN** its kept apps are `a`, `b` and `c`, as the golden file lists

#### Scenario: a seeded slot at another path compiles no dependency {#testing/FR-1618/S2}
- **GIVEN** a slot seeded from that seed at a different absolute path
- **WHEN** real `mix compile` runs in the slot
- **THEN** its output holds no `Compiling` line for `a`, `b` or `c`, and their beams keep their mtimes
