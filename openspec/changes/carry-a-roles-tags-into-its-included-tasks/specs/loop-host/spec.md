## ADDED Requirements

### Requirement: `deployment/FR-444` - a role's include hands its tags to the tasks it loads

Every `include_tasks` and `include_role` task in a shipped role's tasks
SHALL set `apply: tags:` naming at least one tag that role runs under in its
`roles.exs`, so that a converge selecting the role's tag runs the included
tasks. A role with no row of its own SHALL be held to the tags of the roles
that include it. `LagrangeHost.Playbook.untagged_includes/1` SHALL return
each include that breaks the rule with its file, line and role.

#### Scenario: an untagged include is named {#deployment/FR-444/S1}
- **GIVEN** a fixture roles directory whose `roles.exs` gives role `r` the tag `r`, and whose `r/tasks/main.yml` line 4 is an `include_tasks: inner.yml` with no `apply:`
- **WHEN** `untagged_includes/1` reads it
- **THEN** it returns that file, line 4 and role `r`

#### Scenario: the shipped roles hold none {#deployment/FR-444/S2}
- **GIVEN** every roles directory `LagrangeHost.Playbook.package_dirs/0` returns
- **WHEN** `untagged_includes/1` reads them
- **THEN** it returns an empty list

#### Scenario: the tag reaches the loaded tasks only through apply {#deployment/FR-444/S3}
- **GIVEN** a fixture role imported with `tags: [fixture]`, whose `main.yml` includes `inner.yml`, which writes a file
- **WHEN** the play runs with `--tags fixture` under the pinned `ansible-core`, once with `apply: tags: [fixture]` on the include and once without
- **THEN** the file is written in the first run and not in the second

### Requirement: `deployment/FR-445` - a steward whose tasks were skipped fails the converge

With `lagrange_steward_enabled: true`, a task of the `loop_host` role's
`main.yml`, after the steward's include, SHALL fail the play when the
steward's checkout holds no `.git` and no task of `steward_checkout.yml`
ran, naming the checkout and the converge's tag selection. When those tasks
ran, this check SHALL NOT fail the play.

#### Scenario: a skipped steward fails {#deployment/FR-445/S1}
- **GIVEN** the steward enabled, a mirror holding its branch and no checkout, and the steward's include without `apply:`
- **WHEN** the role converges with `--tags loop_host`
- **THEN** the play fails with a message naming the checkout path and `loop_host`

#### Scenario: a converged steward passes {#deployment/FR-445/S2}
- **GIVEN** the steward enabled and a mirror holding its branch
- **WHEN** the role converges with `--tags loop_host` after this change
- **THEN** the checkout exists, its `.git` is a clone of the mirror, and the play does not fail
