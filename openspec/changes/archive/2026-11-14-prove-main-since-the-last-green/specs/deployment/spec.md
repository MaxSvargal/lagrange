## ADDED Requirements

### Requirement: `deployment/FR-295` - a landed main is proved since green, and whole each night

`lagrange-prepush BRANCH SHA SINCE` SHALL run `mix prepush --since SINCE` in
the seat's clone, and without SINCE `mix prepush` as before. `lagrange-green`
(`deployment/FR-258`, `deployment/FR-262`) SHALL pass the current `green`
as SINCE when `green` exists, is an ancestor of the tip it proves, and the
last whole proof recorded in `lagrange-green-full` in the mirror did not
fail. Otherwise, and when `lagrange-green-full-request` exists in the
mirror, it SHALL prove the tip whole. A whole proof asked by that request
SHALL run even when `green` already covers the tip, SHALL consume the
request, and SHALL be skipped when `lagrange-green-full` or
`lagrange-green-failed` already names the tip. Each whole proof SHALL write
`<sha><TAB>passed` or `<sha><TAB>failed <log path>` to
`lagrange-green-full`; a failed one SHALL also write `lagrange-green-failed`
and leave `green`, as a failed proof does under `deployment/FR-258`. The
loop_host play SHALL install for the prepush account a `systemd --user`
`lagrange-green-full.timer`, enabled, on `lagrange_loop_green_full_schedule`
(default `*-*-* 03:00:00`, `Persistent=true`), whose oneshot service writes
the request, and SHALL add a second `PathChanged` on the request to
`lagrange-green.path`; `lagrange-green.service` SHALL run `lagrange-green`
once more when the request exists after its push-request loop. A second
converge SHALL change nothing.

#### Scenario: a tip green is an ancestor of is proved since green {#deployment/FR-295/S1}
- **GIVEN** a mirror whose `green` is the parent of the tip of `main`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip> <green>`, moves `green` to the tip on a pass, and writes no `lagrange-green-full`; and `lagrange-prepush develop <sha> <since>` runs `mix prepush --since <since>`

#### Scenario: without green the tip is proved whole {#deployment/FR-295/S2}
- **GIVEN** a mirror with no `green`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip>` with no SINCE, writes `<tip><TAB>passed` to `lagrange-green-full`, and moves `green` to the tip

#### Scenario: the nightly request proves a covered tip whole {#deployment/FR-295/S3}
- **GIVEN** a converged loop host, a mirror whose `green` is the tip, and `lagrange-green-full-request` written by the timer's service
- **WHEN** `lagrange-green.service` runs
- **THEN** `lagrange-green` runs once, proves the tip whole, writes `lagrange-green-full`, and removes the request; with `lagrange-green-full` already naming the tip it proves nothing and removes the request; the converge writes and enables the timer, watches the request in the path unit, and a second converge changes nothing

#### Scenario: a failed whole proof marks main red and keeps the next proof whole {#deployment/FR-295/S4}
- **GIVEN** a mirror whose `green` is the tip and a nightly request, and a prepush that fails
- **WHEN** `lagrange-green` runs, and runs again after `main` moves and the prepush passes
- **THEN** the first run writes `<tip><TAB>failed <log>` to `lagrange-green-full` and the log to `lagrange-green-failed`, leaves `green` and exits 1; the second proves the new tip whole, writes `passed`, moves `green` and removes the marker
