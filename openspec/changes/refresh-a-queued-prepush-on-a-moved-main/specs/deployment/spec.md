## ADDED Requirements

### Requirement: `deployment/FR-416` - a prepush run of a branch proves its commit merged with the mirror's main, or refuses on a conflict

For a run of a branch other than `main`, `lagrange-prepush` SHALL check out the run's commit S. When S does not contain the mirror's main M, it SHALL merge M into S in the seat clone. The merge SHALL use the identity `lagrange-prepush`, the committer date of M and the message `Merge main <M short> into <branch> at <S short> for prepush`, and the log SHALL print `refresh: <S short> + main <M short> = <R short>`. The unit SHALL then run the derive phase of `coding-loop/FR-389` on the merge R and SHALL run the gate on R. The unit SHALL do this when it starts, and SHALL do it again as the `GATEHOUSE_BASE_REFRESH` command of `testing/FR-1316`. That command SHALL first drop what an earlier derive left. A merge that conflicts SHALL be aborted and SHALL end the run before its first step, with exit 1 and a verdict row `stale base` that names M and each conflicting path. A run whose S contains M SHALL prove S unchanged. A run of `main`, and a nightly run, SHALL never be merged and SHALL set no refresh command.

#### Scenario: the train that waited behind two runs {#deployment/FR-416/S1}
- **GIVEN** a fixture mirror where branch `land/x` is at S, cut from main A, and main has moved to B by a commit that touches no file S changes
- **WHEN** a run of `land/x` at S starts, and again when its gate finds the base behind after its wait
- **THEN** the log holds `refresh: <S short> + main <B short> = <R short>`, R has parents S and B, the gate's base line names B, and no `testing/FR-1234` refusal is printed

#### Scenario: a conflicting main {#deployment/FR-416/S2}
- **GIVEN** the mirror of S1, where B changes a line of `mix.lock` that S also changes
- **WHEN** the run starts
- **THEN** it ends with exit 1 before any step, the verdict row reads `stale base` and names B and `mix.lock`, the seat clone holds no merge in progress, and the seat is free within 5 s

#### Scenario: a branch already on main {#deployment/FR-416/S3}
- **GIVEN** a branch at S that contains the mirror's main
- **WHEN** its run starts
- **THEN** no merge is made and the gate proves S

#### Scenario: main itself {#deployment/FR-416/S4}
- **GIVEN** a run of `main` at S while the mirror's `main` has moved past S
- **WHEN** it starts
- **THEN** no merge is made and no `GATEHOUSE_BASE_REFRESH` is set in its unit

### Requirement: `deployment/FR-417` - a green refreshed run names and publishes the merge it proved

When a run that refreshed ends green, its verdict row SHALL name the merge R as its commit and S as `refreshed_from`. `lagrange-prepush --wait` SHALL print `refreshed <S short> to <R short>`. The unit SHALL push R to the branch on the mirror it fetched from, as a fast-forward leased on S. When the lease fails because the branch has moved past S, the unit SHALL keep the verdict and print `refresh: <branch> moved past <S short>, <R short> not published`. A run that ends red SHALL push nothing. A run that did not refresh SHALL record its verdict as today.

#### Scenario: a green refresh lands as proved {#deployment/FR-417/S1}
- **GIVEN** the run of `deployment/FR-416/S1`, ending green
- **WHEN** the unit ends
- **THEN** the verdict row names R and `refreshed_from` S, the mirror's `land/x` is R, and `--wait` printed `refreshed <S short> to <R short>`

#### Scenario: the branch moved meanwhile {#deployment/FR-417/S2}
- **GIVEN** the run of S1, where a person pushed T on top of S to `land/x` while it ran
- **WHEN** the unit ends green
- **THEN** `land/x` stays T, the verdict row names R, and the log names `land/x`, S and R as not published

#### Scenario: a red refresh {#deployment/FR-417/S3}
- **GIVEN** the run of S1, ending red
- **WHEN** the unit ends
- **THEN** `land/x` stays S and the verdict row names R and `refreshed_from` S
