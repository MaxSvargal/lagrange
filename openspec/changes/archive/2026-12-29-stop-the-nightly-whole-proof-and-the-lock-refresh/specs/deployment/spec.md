## RENAMED Requirements

- FROM: `### Requirement: `deployment/FR-295` - a landed main is proved since green, and whole each night`
- TO: `### Requirement: `deployment/FR-295` - a landed main is proved since green, and whole on request`

## MODIFIED Requirements

### Requirement: `deployment/FR-295` - a landed main is proved since green, and whole on request

`lagrange-prepush BRANCH SHA SINCE` SHALL run `mix prepush --since SINCE` in
the seat's clone, and without SINCE `mix prepush` as before. `lagrange-green`
(`deployment/FR-258`, `deployment/FR-262`) SHALL pass the current `green`
as SINCE when `green` exists, is an ancestor of the tip it proves, and the
last whole proof recorded in `lagrange-green-full` in the mirror did not
fail. Otherwise it SHALL prove the tip whole, and SHALL prove nothing when
`lagrange-green-full` or `lagrange-green-failed` already names the tip.
Each whole proof SHALL write `<sha><TAB>passed` or `<sha><TAB>failed <log
path>` to `lagrange-green-full`; a failed one SHALL also write
`lagrange-green-failed` and leave `green`, as a failed proof does under
`deployment/FR-258`. The loop_host play SHALL install for the prepush
account a `systemd --user` oneshot `lagrange-green-full.service` that runs
`lagrange-green` for each prepush repository. It SHALL install and enable
`lagrange-green-full.timer` (`Persistent=true`) only when
`lagrange_loop_green_full_schedule` is set; the default SHALL be empty, and
an empty schedule SHALL remove the timer and its link and stop the timer.
A second converge SHALL change nothing.

#### Scenario: a tip green is an ancestor of is proved since green {#deployment/FR-295/S1}
- **GIVEN** a mirror whose `green` is the parent of the tip of `main`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip> <green>`, moves `green` to the tip on a pass, and writes no `lagrange-green-full`; and `lagrange-prepush develop <sha> <since>` runs `mix prepush --since <since>`

#### Scenario: without green the tip is proved whole {#deployment/FR-295/S2}
- **GIVEN** a mirror with no `green`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip>` with no SINCE, writes `<tip><TAB>passed` to `lagrange-green-full`, and moves `green` to the tip

#### Scenario: the nightly request proves a covered tip whole {#deployment/FR-295/S3}
- **GIVEN** a converged loop host with a prepush row and the default schedule
- **WHEN** `lagrange-green-full.service` runs twice, and the play converges with a schedule set, again, and then without it
- **THEN** no timer is written or linked by default, the service proves the tip once, and a second converge changes nothing; a set schedule writes and links the timer and its second converge changes nothing; the empty schedule removes the timer and its link and keeps the service

#### Scenario: a failed whole proof marks main red and keeps the next proof whole {#deployment/FR-295/S4}
- **GIVEN** a mirror whose `green` is the tip and a nightly request, and a prepush that fails
- **WHEN** `lagrange-green` runs, and runs again after `main` moves and the prepush passes
- **THEN** the first run writes `<tip><TAB>failed <log>` to `lagrange-green-full` and the log to `lagrange-green-failed`, leaves `green` and exits 1; the second proves the new tip whole, writes `passed`, moves `green` and removes the marker
