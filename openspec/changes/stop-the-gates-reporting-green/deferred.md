# Deferred: the GitHub run

The repository's owner declined GitHub CI on 2026-11-05 ("No. Not now.").
The workflow, the tests that read it and the object store script for a runner
are on the branch `lane/gates-ci`, at `a1395c29`. This file keeps the spec text
they answer, fenced and out of `specs/`, so that archiving this change does not
promote it. A change that brings the run back takes it from here and from that
branch.

## `testing/FR-925`, the remote run

The requirement's first sentence and its first scenario, as they stood:

```markdown
The repository SHALL run the full push gate outside the pusher's machine, for each pull request and each push to `main`.

#### Scenario: the remote run is the gate {#testing/FR-925/S1}
- **WHEN** the repository's workflow file is read
- **THEN** it runs `mix prepush` on pull requests and pushes to `main`, and no second CI definition remains
```

## `deployment/FR-025`, the pipeline

This was `specs/deployment/spec.md`. The living `deployment/FR-025` keeps GitLab
as the one pipeline until the run comes back.

```markdown
## REMOVED Requirements

### Requirement: `deployment/FR-025` — CI runs the gates developers run

**Reason**: GitLab is gone; the repository's only remote is GitHub, and the pipeline moves with it.
**Migration**: re-added under the same id below, with the workflow as the one pipeline.

## ADDED Requirements

### Requirement: `deployment/FR-025` — the one pipeline runs the gates developers run

`.github/workflows/prepush.yml` MUST be the only pipeline definition. Each of its
jobs MUST run one gate a developer runs — `mix precommit`, `mix prepush` or
`mix gatehouse.run <gate>` for a gate `Ops.Gates` lists — after setup
commands only. A check that CI would run and no gate runs MUST become a gate
step first.

A job with its own script drifts from the check a developer runs, and its
failure cannot be reproduced locally with one command.

#### Scenario: every checking job runs a gate {#deployment/FR-025/S1}

- **WHEN** each job of `.github/workflows/prepush.yml` is read
- **THEN** it runs a gate command `Ops.Gates.tables/0` names
- **AND** every other `mix` command it runs is a setup task

#### Scenario: GitHub Actions is the only pipeline {#deployment/FR-025/S2}

- **WHEN** the repository is read
- **THEN** `.github/workflows/` holds that one file, and there is no `.gitlab-ci.yml`, no `ci/` and no `ops/ci/successors.yml`
```
