## Context

A serving row's unit is written by `tasks/serve_row.yml`; the role has no
step for a row that leaves `lagrange_serve_rows`, and none at all once the
list is empty.

## Decisions

### D1. Retire the unit, keep the data

A dropped row's unit is stopped, disabled and removed, the same way
`deployment/FR-400` removes its site: only a file whose first line is the
role's header, so a hand-made unit stays and is named. The account, the
database, the release directory and the secrets stay, so serving the row
again needs only the row back and a release install.

Alternative: rewrite the unit with the `deployment/FR-2626` text and leave
it. Rejected: a unit for a row nobody serves is a start at boot that fails or
idles forever, and a converge would still skip it with no serving row.

### D2. The retirement runs outside `serve.yml`

`tasks/serve.yml` runs only while something serves; the retirement must also
run when the last row goes, so it sits in `tasks/main.yml` with no `when`.
`lagrange_serve_names` is empty then, and every role-written serve unit goes.

### D3. A restarting system unit is counted from the journal

The collector counts `Scheduled restart job` lines of `journalctl -u UNIT`
in the last 15 min for each `lagrange-*.service` and `*-serve.service`, the
way `coding-loop/FR-1962` counts a loop account's units, and writes them as
`restarts-system.txt`. The pass already reads every `restarts-SCOPE.txt`, so
only its act text changes for the system scope. `NRestarts` is not used: it
counts since the unit loaded.

## Risks / Trade-offs

- A unit named `*-serve.service` that another role wrote with this role's
  header would be retired; no other role writes that header.

## Forward review

### Related changes

Extends `deployment/FR-345` (the serve unit), `deployment/FR-400` (pruning
what the role wrote), `deployment/FR-2626` (the unit's condition and start
limit), `deployment/FR-1616` and `coding-loop/FR-1962` (the collector and the
restart alert).

### Options

Two-way door: a unit file the next converge rewrites once its row is back.

### Load and time budget

One shell script per converge over the unit directory; per collector run, two
journal reads for each listed system unit that exists.

### Complexity

O(units) per converge and per collector run.

### Resource bounds

No new process or file beyond `restarts-system.txt`.

### Recursion and re-entry

A second converge finds nothing to retire and changes nothing.

### Failure and degraded mode

A failed `disable` leaves the file removed and the daemon reloaded; the unit
is gone from systemd after the reload. A failed listing writes
`unread-system.txt`, which the pass reports.

### Security and tenancy

The script runs as root under the converge, as `lagrange-serve-sites` does,
and touches only role-written unit files.

### Public interface

New role file `lagrange-serve-units`; new collector file `restarts-system.txt`.

### Observability

`loop_host_unit_restart_loops_and_refused_keys` (the restarts of a serve unit
per hour), expected 0; a restart loop now raises `restarts:system:UNIT`.

### Second and third step

Static sites and other per-row units can be retired the same way.
