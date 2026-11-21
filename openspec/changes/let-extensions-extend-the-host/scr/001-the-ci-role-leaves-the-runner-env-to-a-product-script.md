# SCR-001: the `ci` role leaves the database env of CI jobs to a product script

Status: accepted

Recommended: accept: task 4.2's `ci` role also gives runners the `LAGRANGE_DB_*` env and replaces Axonn's `ops/ci/env.sh` and `axonn-deploy.j2`; behaviour NO.

Covers: openspec/changes/let-extensions-extend-the-host/tasks.md#4.2

## Trigger

Signature: repeat-gap
Criterion: `deployment/FR-280/S2`
Iterations affected: 0 (planning audit, 2026-11-12)
Cost to date on this criterion: $0.00

## Current text

`tasks.md`:

> - [ ] 4.2 Ship the `ci` role (accounts include, `lagrange-as`, runner units, CI cluster) and read `ci:`. Verify `deployment/FR-280/S2` and a `ci` molecule `--check`. Oracle: the play appears for a product with no `ci:`.

`design.md`, D5: "`ci:` names roles for hosts in group `ci`. lagrange_host ships a `ci` role that includes `accounts`, registers runners through the framework's `/usr/local/bin/lagrange-as` ..., installs the GitLab runner units, and creates the CI cluster ..."

## Why the loop cannot satisfy it

Axonn's `roles/ci/tasks/database.yml` creates cluster `ci` on port 5435 owned by the build account, with its superuser password in `~/.ci-db-superpass`. CI jobs reach it only because `ops/ci/env.sh` (26 lines) reads that file and exports `AXONN_DB_*`, mirrored to `LAGRANGE_DB_*`, which the framework reads (`deployment/FR-121/S6`: `LAGRANGE_DB_HOST` wins). Task 4.2 as written moves the role and cluster but not this env, so a second product's CI jobs would reach the cluster only by copying `env.sh`. Axonn's `ci/templates/axonn-deploy.j2` also copies the cutover grant list; task 1.2 adds the probe grant to the framework's `cutover.sudoers.j2`, which makes it a pure copy.

## Fault layer

Task

The requirement already says CI is a framework play; the task's list omits one of the role's parts.

## Proposed replacement

Task 4.2:

> - [ ] 4.2 Ship the `ci` role (accounts include, `lagrange-as`, runner units, CI cluster) and read `ci:`. The runner config sets `LAGRANGE_DB_HOST`, `LAGRANGE_DB_PORT` and `LAGRANGE_DB_SUPERUSER` in `environment`, and a `pre_build_script` exports `LAGRANGE_DB_SUPERPASS` from the build account's superpass file; the deploy grant is the accounts role's `cutover.sudoers.j2`. Verify `deployment/FR-280/S2` and a `ci` molecule `--check` that renders the runner config with those keys. Oracle: the play appears for a product with no `ci:`; a job script with no `source` line reaches the cluster in the molecule run.

Migration line for Axonn, in design D5: "Axonn deletes `ops/ansible/roles/ci/`, `ops/ansible/ci.yml`, `ops/ci/env.sh` and the `source ops/ci/env.sh` line in its CI file."

## Behavior change?

**NO**

CI jobs see the same `LAGRANGE_DB_*` values today (through `env.sh`'s mirror) and after (through the runner). The `AXONN_DB_*` names are read only by `env.sh`'s mirror lines.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/
- [x] tasks.md: 4.2 (applied)
- [x] design.md: D5's migration line (applied)
- [ ] tests

## Alternatives considered

- Ship `env.sh` in the package for products to `source`. Rejected: every product's CI file then carries the line, and a job that forgets it fails at its first database call.
- A new change for the CI role. Rejected: this change's D5 already owns the role; the gap is one part of it.

## Decision

By: operator (person)
Date: 2026-11-21
Rationale: accepted as recommended, so Axonn can delete `ops/ci/env.sh` (operator, in chat: "a) Accept: Axonn will be able to delete ops/ci/env.sh.").
