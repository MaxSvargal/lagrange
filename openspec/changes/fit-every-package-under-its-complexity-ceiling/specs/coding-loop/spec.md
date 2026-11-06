## ADDED Requirements

### Requirement: `coding-loop/FR-208` - a hand-back is refused when the lane made a limit worse

When the whole-tree checks of the trial merge (`testing/FR-1034`) pass,
`mix gatehouse.handback` SHALL run `mix gatehouse.limits --diff --base
BASE` in the trial worktree, BASE being the ref it merged. When that exits
1 the hand-back SHALL fail: the recorded verdict (under the merged tree's
hash) SHALL have status `failed` and one failed step named `limits` whose
finding is the first line of the report, the printed message SHALL list
every line of the report, and it SHALL name the two ways out: lower the
measure, or decide the raise in the lane's own change design and end the
row with `# change: <id>` (`verification/FR-1093`). A limit the diff did
not worsen SHALL NOT refuse the hand-back, and the limit steps of the
gates SHALL stay `warned` (`testing/FR-059`). When the whole-tree checks
fail, the limits command SHALL NOT run and the verdict SHALL name only the
failed checks.

#### Scenario: growth is refused {#coding-loop/FR-208/S1}
- **GIVEN** a lane whose commit adds a second module over 400 lines to a package with row `modules_over_400 1`, and a base with one
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero, the printed message names the package, the row and the new module, and it names the two ways out

#### Scenario: someone else's overrun is not the lane's {#coding-loop/FR-208/S2}
- **GIVEN** a base whose package `p` is over its row, and a lane that edits a file of another package only
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits 0 and records an `ok` verdict

#### Scenario: a decided raise passes {#coding-loop/FR-208/S3}
- **GIVEN** the lane of S1 with the row raised to `2 # change: <id>`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits 0

#### Scenario: the verdict records the refusal {#coding-loop/FR-208/S4}
- **GIVEN** the lane of S1
- **WHEN** `mix gatehouse.handback` runs and the verdict record is read for the merged tree's hash
- **THEN** the verdict has status `failed` and a failed step `limits` whose finding names the package and the row

#### Scenario: failed checks hide the limits run {#coding-loop/FR-208/S5}
- **GIVEN** the lane of S1 whose whole-tree command also fails, and a recording shim for the limits command
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the shim recorded no limits call and the verdict's failed steps are those of the whole-tree command

### Requirement: `coding-loop/FR-209` - the lane skills tell a lane what the hand-back refuses

`lagrange-lane-protocol/SKILL.md` SHALL direct a lane, before it hands
back, to run `mix gatehouse.limits --diff` and to clear each line it
prints by lowering the measure or by deciding the raise in the lane's own
change design, and SHALL say a raise is never the way to pass a check. It
SHALL stay under 200 lines with no Cyrillic and keep every marker of
`coding-loop/FR-147`. `lagrange-reviewer/references/landing.md` SHALL say
a hand-back whose verdict failed at the step `limits` goes back to its lane
and is not landed.

#### Scenario: the lane protocol {#coding-loop/FR-209/S1}
- **GIVEN** `lagrange-lane-protocol/SKILL.md`
- **WHEN** the plugin test runs
- **THEN** the file holds `mix gatehouse.limits --diff` and "decide the raise", has fewer than 200 lines and no Cyrillic, and still holds each marker of `coding-loop/FR-147/S1`

#### Scenario: the landing reference {#coding-loop/FR-209/S2}
- **GIVEN** `lagrange-reviewer/references/landing.md`
- **WHEN** the plugin test runs
- **THEN** the file holds the step name `limits` beside the words "goes back to its lane"
