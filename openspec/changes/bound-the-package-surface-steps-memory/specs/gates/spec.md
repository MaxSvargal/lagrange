## ADDED Requirements

### Requirement: `gates/FR-1999` - the package_surface step holds its memory to what the trees it reads hold

A directory walk of a gate run (`testing/FR-1055`) SHALL take a directory as a repository top only when its `.git` is a
file or a directory holding `HEAD`, as git does, and SHALL pass a `.git` directory without `HEAD` over. The
`package_surface` step SHALL walk its consumer roots in its own process, not one process per root holding its own copy
of the run's listing. On the Lagrange tree the step alone SHALL hold under 2048 MB of anon memory at its unit's peak
on a lane-gate seat (`testing/FR-1586`), with its findings unchanged.

#### Scenario: a stray .git lists no enclosing tree {#gates/FR-1999/S1}
- **GIVEN** two consumer roots `base/a/lib` and `base/b/lib` under a directory that holds an empty `.git` directory and 6000 sibling files
- **WHEN** `Gatehouse.PackageSurface.uses/2` reads the two roots within one memoized run
- **THEN** the run's memo holds no listing of the enclosing directory and stays under 100000 bytes

#### Scenario: the uses do not change {#gates/FR-1999/S2}
- **GIVEN** the roots of S1
- **WHEN** their uses are read without the stray `.git` and then with it
- **THEN** both are equal and hold the call `B.run/1`
