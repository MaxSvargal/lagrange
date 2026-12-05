## ADDED Requirements

### Requirement: `coding-loop/FR-2050` - a union-merge file takes no path lock

`Lagrange.Loop.Locks.claim/2` SHALL make no `path:` lock for a regular file an open task names when `git check-attr merge` in the repository root gives `union` for it, since two branches that append to it merge without a conflict. It SHALL read the attribute with one call for all named files. A directory, a missing file and a file with any other `merge` value SHALL keep their `path:` lock under `coding-loop/FR-402`, and a failed call SHALL keep every lock.

#### Scenario: a union log is not locked {#coding-loop/FR-2050/S1}
- **GIVEN** a repository whose `.gitattributes` holds `docs/agents/measurements.md merge=union` and change A with an open task naming `docs/agents/measurements.md`
- **WHEN** A's claim is derived
- **THEN** it holds no `path:docs/agents/measurements.md` lock

#### Scenario: two changes append to one union log {#coding-loop/FR-2050/S2}
- **GIVEN** that repository, changes A and B whose open tasks both name `docs/agents/measurements.md`, and changes C and D whose open tasks both name `lib/a.ex` with `merge=text`
- **WHEN** their claims are compared
- **THEN** A and B do not conflict, and C and D conflict on `path:lib/a.ex`

#### Scenario: a directory and a missing file keep their locks {#coding-loop/FR-2050/S3}
- **GIVEN** a repository whose `.gitattributes` holds `docs/** merge=union`, so `git check-attr` gives `union` for the directory `docs/agents` too, change E with an open task naming `docs/agents`, and change F naming the missing file `docs/agents/new.md`
- **WHEN** their claims are derived and compared
- **THEN** E holds `path:docs/agents`, F holds `path:docs/agents/new.md`, and they conflict
