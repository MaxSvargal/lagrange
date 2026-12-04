## Why

The steward on the dev server has skipped every pass since 2026-11-16, as
reported to this lane on 2026-11-19: its unit's `WorkingDirectory`, the
steward's checkout, was never made. The host was converged with
`--tags loop_host`. The generated playbook runs the role by
`import_role` tagged `loop_host`
(`packages/lagrange_host/lib/lagrange_host/playbook.ex:673-679`), so every
task written in the role's files carries the tag. The steward's tasks are
not written there: `main.yml` pulls them in with
`ansible.builtin.include_tasks: steward.yml` under
`when: lagrange_steward_enabled`
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:88-90`).
Ansible gives the tags of a dynamic include to the include task only, not to
the tasks it loads, unless the include sets `apply: tags:`. Under
`--tags loop_host` the include runs and loads `steward.yml`, and each loaded
task, untagged, is skipped, the checkout of `steward_checkout.yml` among them.

The steward is one case of 26. Of the 41 `include_tasks` and
`include_role` tasks in the shipped roles, 15 set `apply: tags:` (for
example `roles/databases/tasks/main.yml:24-25`, `roles/confinement/tasks/main.yml:31-32`)
and 26 do not. In `loop_host` alone the untagged ones are the steward, the
serve rows, the AppArmor profiles, every account's checkouts, repositories,
prepush, lane gate and browser (`checkouts.yml:11`, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:115-163`,
`docker.yml:89`, `repo.yml:264`, `serve.yml:20-81`, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:33-69`). A
`--tags loop_host` converge reports success while it leaves all of them
untouched. Nothing checks the convention, and nothing after the include
looks at what the steward's unit needs.

## What Changes

- **An include carries its role's tags (`deployment/FR-444`).** Every
  `include_tasks` and `include_role` in a shipped role's tasks sets
  `apply: tags:` naming a tag its role runs under in `roles.exs`, as the
  15 that work already do. The 26 others gain it. A package test reads every
  roles directory the playbook reads and names each include that lacks it,
  file and line; a second test runs a fixture role under the pinned
  `ansible-core` to pin the premise.
- **A missing steward checkout fails the converge where a tag cannot skip
  the check (`deployment/FR-445`).** A task written in `main.yml` itself,
  after the steward's include and so tagged as the role is, fails the play
  when the steward is enabled, its checkout is missing and the steward's
  tasks did not run, naming the checkout and the tag selection.

## Non-Goals

- Failing the converge when the steward's tasks ran and could not clone
  (a mirror without the branch, a failed fetch). That is `deployment/FR-441`
  of `fix-three-loop-host-silences-found-on-1119` (lane
  `loop-machinery-1119`, draft). Its checks sit inside `steward_checkout.yml`,
  which a tag selection skips; FR-445 is the check that a skip cannot reach.
- A watch item for a silent steward: `coding-loop/FR-591` of the same draft.
- Converting includes to `import_tasks`. Most of the 26 loop or read a
  registered value, which an import cannot; one rule for all is kept.
- Changing which tags a role runs under, or the generated playbook.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-host`: `deployment/FR-444` and `deployment/FR-445` (added).

## Metric

- Shipped includes without `apply: tags:`: 26 of 41 on the base, counted
  from `git grep` by task 3.1. Target 0.
- Steward passes skipped on the dev server since 2026-11-16: every pass, as
  reported to this lane. Target 0 after the next `--tags loop_host` converge.

## Impact

- `lagrange_host`: the tasks of the roles `loop_host`, `backups`,
  `databases`, `drift`, `toolchain`; `LagrangeHost.Playbook`
  (`untagged_includes/1`); a new test file and new cases in
  `test/loop_host_steward_test.exs`.
- `lagrange_hosting`: the `gateway` role's `prewarm.yml:2`.
