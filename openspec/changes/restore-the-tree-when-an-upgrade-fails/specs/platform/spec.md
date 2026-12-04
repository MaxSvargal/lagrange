## ADDED Requirements

### Requirement: `platform/FR-349` - a failed upgrade leaves the product's tree as it found it

When any step of `mix lagrange.upgrade` fails, including a step after the
upgraders and a step of a handed-off run, the task SHALL save the tree it
wrote as a commit under `refs/lagrange/upgrade/<new8>`, SHALL put every
tracked and untracked file of the product back as it was when the run
started, SHALL remove each file the run added, SHALL fetch `deps/lagrange`
at the old pin, and SHALL print each restored path and the ref. Ignored
files other than `deps/lagrange` SHALL be left as they are.

#### Scenario: a red precommit after the rewrites {#platform/FR-349/S1}
- **GIVEN** a fixture product with a generated `site.yml` and an untracked file of its own, and a new ref whose `precommit` fails
- **WHEN** `mix lagrange.upgrade` runs to the new ref
- **THEN** it exits non-zero, `git status --porcelain` is what it was before the run, the untracked file is unchanged, and `refs/lagrange/upgrade/<new8>` holds the rewritten `site.yml`

#### Scenario: a file the run added is removed {#platform/FR-349/S2}
- **GIVEN** the product of S1 and an upgrader that adds `lib/new.ex` and then fails
- **WHEN** `mix lagrange.upgrade` runs to the new ref
- **THEN** `lib/new.ex` is gone, and the output names it and the ref

#### Scenario: a passing upgrade keeps its work {#platform/FR-349/S3}
- **GIVEN** the product of S1 and a new ref whose steps all pass
- **WHEN** `mix lagrange.upgrade` runs to the new ref
- **THEN** the rewritten `site.yml` is in the tree and no `refs/lagrange/upgrade/` ref exists
