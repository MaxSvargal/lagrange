## ADDED Requirements

### Requirement: `testing/FR-1590` - the lane gate offers the affected step for every product

`lagrange-lane-gate REPO precommit-step:affected` SHALL run the affected test selection of the product for every repository: the product's declared `affected` step when it has one, otherwise `mix gatehouse.affected --since-base`. A step name the product does not declare, other than `affected`, SHALL be refused with the names of the steps the product declares and `affected`, and the usage line SHALL say that `precommit-step:NAME` takes a declared step or `affected`.

#### Scenario: a product without an affected step runs the selection {#testing/FR-1590/S1}
- **GIVEN** a repository whose gates declare no step named `affected`
- **WHEN** `precommit-step:affected` is run on a bundle
- **THEN** the run line is `mix gatehouse.affected --since-base` after the prepare line and the gate ends with that command's status

#### Scenario: a declared step wins {#testing/FR-1590/S2}
- **GIVEN** a repository whose gates declare `affected`
- **WHEN** `precommit-step:affected` is run
- **THEN** the run line is `mix gatehouse.step affected --all`

#### Scenario: an unknown step names the steps {#testing/FR-1590/S3}
- **GIVEN** a repository that declares the steps `readonly` and `precommit`
- **WHEN** `precommit-step:nosuch` is run
- **THEN** the gate refuses before taking a seat and the message lists `readonly`, `precommit` and `affected`
