## ADDED Requirements

### Requirement: `gates/FR-1594` - a tree verdict stands only under the inputs it was recorded with

`Gatehouse.Verdicts.record/2` SHALL add to every row `inputs`, a digest of what outside the tree decides a verdict: the checkout's `mix.lock`, the evaluated gate settings, the code of the `:gatehouse` modules whose source is not in the judged tree, the Elixir and OTP releases and the knobs `GATEHOUSE_ALL`, `GATEHOUSE_CLOSURE`, `GATEHOUSE_FLAKE_BUDGET`, `GATEHOUSE_TIERS`, `GATEHOUSE_TIME_BUDGET` and `GATEHOUSE_WARNS_AHEAD`. `Gatehouse.Verdicts.fetch/3` SHALL return a tree's last verdict only when its `inputs` equals the digest of the reader's checkout, and nil otherwise, so the commit gate (`testing/FR-1344`) and `mix precommit` run the gate. A row without `inputs` SHALL be read as before.

#### Scenario: the same inputs reuse the verdict {#gates/FR-1594/S1}
- **GIVEN** a checkout with a green precommit verdict recorded on tree T
- **WHEN** the verdict of T is fetched with nothing changed
- **THEN** the green verdict is returned

#### Scenario: another deps lock does not reuse it {#gates/FR-1594/S2}
- **GIVEN** the checkout of S1 whose `mix.lock` on disk is then changed, the tree T unchanged
- **WHEN** the verdict of T is fetched
- **THEN** none is returned

#### Scenario: other settings do not reuse it {#gates/FR-1594/S3}
- **GIVEN** the checkout of S1 whose `.gatehouse.exs` reads a variable, and that variable then set to another value
- **WHEN** the verdict of T is fetched
- **THEN** none is returned

#### Scenario: another judging environment does not reuse it {#gates/FR-1594/S4}
- **GIVEN** the checkout of S1 and `GATEHOUSE_TIERS=off` set after the verdict was recorded
- **WHEN** the verdict of T is fetched
- **THEN** none is returned

#### Scenario: a row without inputs is read as before {#gates/FR-1594/S5}
- **GIVEN** a row on tree T with status `ok` and no `inputs`, appended to the record by a host script
- **WHEN** the verdict of T is fetched
- **THEN** that row is returned

#### Scenario: the commit gate runs again under other settings {#gates/FR-1594/S6}
- **GIVEN** a gated fixture checkout whose `.gatehouse.exs` reads a variable, a green precommit verdict recorded on the staged tree, and the variable set to another value after it
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=orchestrator`
- **THEN** the hook does not print `precommit: passed on tree <short>`, the gate's step runs and the commit is made
