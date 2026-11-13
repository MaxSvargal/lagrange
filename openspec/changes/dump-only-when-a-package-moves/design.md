## Context

`package_dump.yml` reads the installed versions of the three database
packages with `dpkg-query` and runs the dump when
`results | map(attribute='stdout') | list != results | map(attribute='item.want') | list`.
That is an inequality test. It is true for a missing package, an older
build (a change), and a newer build (no change by this role). Only the first
two are changes. The dump command prints `dumped ...`, which sets `changed`.

## Goals / Non-Goals

**Goals:** dump exactly when a package would be installed or raised; keep a
converge on a stable host free of changes and dumps.

**Non-Goals:** downgrading a newer build (D3).

## Decisions

### D1. Compare by dpkg order, not by text

Each package's moving state is `dpkg --compare-versions INSTALLED lt WANT`,
or an empty `dpkg-query` output (absent). One extra task with
`changed_when: false` and `check_mode: false` runs it per package and the
dump `when` becomes "any package moves". Text order would misjudge
`18.10` against `18.9`; dpkg order is what apt uses.

### D2. The test covers all three positions

The test plays `package_dump.yml` with the installed version equal to the
pin, older, absent, and newer. Equal and newer write no dump and report no
change; older and absent dump once. The newer case is the one missing today.

### D3. The pin is a floor

With a newer build installed, the install task and the read-back
(`item.stdout == item.item.want`) acted on a pin as an exact version. Three
choices were open: accept a newer build, downgrade after a dump, or refuse.
The pin is made a floor: the install task skips a package that dpkg sorts
at or above its pin, and the read-back passes when the installed version is
not lower than the pin. A downgrade of a running PostgreSQL server risks
the cluster's data and runs against the distribution's security updates; a
refusal would make every converge on such a host fail. Decided on
2026-11-14 by the orchestrator for the owner under standing permission 13.
