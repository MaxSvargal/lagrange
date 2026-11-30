## ADDED Requirements

### Requirement: `coding-loop/FR-892` - the Lagrange loop on its host pushes what it lands

Lagrange's `.gatehouse.exs` SHALL set `loop: [push:]` to true when the
environment variable `LAGRANGE_LOOP_PUSH` is `1`, and to false
otherwise. The loop host's row of Lagrange SHALL set that variable
through the row's `env` (`deployment/FR-301`), so a landing on the loop
host sends its merge to the mirror and a landing on another machine
sends nothing.

#### Scenario: the host's row turns the push on {#coding-loop/FR-892/S1}
- **GIVEN** `LAGRANGE_LOOP_PUSH=1` in the environment
- **WHEN** the repository's `.gatehouse.exs` is read
- **THEN** `loop: [push:]` is `true`

#### Scenario: no variable, no push {#coding-loop/FR-892/S2}
- **GIVEN** an environment without `LAGRANGE_LOOP_PUSH`
- **WHEN** the repository's `.gatehouse.exs` is read
- **THEN** `loop: [push:]` is `false`

### Requirement: `coding-loop/FR-893` - a landing that cannot publish its base stops before the gate

With `push: true`, after the base followed `origin` and before the
finish gate runs, `Lagrange.Loop.Land.land/5` SHALL compare the local
base with the fetched `origin` base. When the local base holds commits
`origin`'s base lacks, it SHALL return `{:error, :push, detail}` naming
both commits and the count of unpublished commits, run no gate, push
nothing and move no branch.

#### Scenario: a base ahead of the mirror stops the landing at once {#coding-loop/FR-893/S1}
- **GIVEN** `push: true` and a local `main` holding one commit `origin/main` lacks
- **WHEN** a branch lands
- **THEN** the result is `{:error, :push, detail}` naming both commits and `1`, the gate ran no time, and `main` on both sides is unchanged

#### Scenario: a base equal to the mirror lands as before {#coding-loop/FR-893/S2}
- **GIVEN** `push: true` and a local `main` equal to `origin/main`
- **WHEN** a branch lands
- **THEN** the gate ran once and `origin`'s `main` is the merge commit
