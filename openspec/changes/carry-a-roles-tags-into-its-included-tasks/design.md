## Context

`LagrangeHost.Playbook` writes each role as
`ansible.builtin.import_role` with `tags: [<the role's tags>]`
(`playbook.ex:673-679`), the tags read from the role's row in
`roles.exs` (for `loop_host`, `{"loop_host", ~w(loop_host)}`,
`packages/lagrange_host/priv/ansible/roles/roles.exs:17`). An import is static, so its tags reach
each task written in the role's files, the include tasks included. A
dynamic include is not: the tasks it loads keep only their own tags, and an
`apply:` block is the one way to hand them more. The playbook's own
`included/3` helper already writes `apply: tags: [always]` on its
`include_role` tasks (`playbook.ex:617-627`), and 15 role includes set
`apply: tags:` with their role's tag. 26 do not (listed in the proposal).

The steward's unit names its checkout as `WorkingDirectory`
(`templates/lagrange-steward.service.j2`). The checkout is made only in
`steward_checkout.yml`, imported by `steward.yml`, which `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:88-90`
includes. Inside `steward_checkout.yml` a mirror without the branch is a
debug line (`steward_checkout.yml:12-18`), and the test
"a mirror without main leaves no checkout and is named" pins exit 0
(`test/loop_host_steward_test.exs:230-236`).

## Goals / Non-Goals

**Goals:** a converge under a role's tag converges all of that role; a
converge that leaves the steward's unit with no working directory because
the steward's tasks never ran fails and says why.

**Non-Goals:** see the proposal.

## Decisions

- **D1. `apply: tags:` with the role's own tag, on every include.** Each
  include in a role's tasks file sets `apply: tags:` holding at least one
  tag of that file's role in `roles.exs`, and may add a narrower tag, as
  `backups` does (`[backups, backup_units]`). *Alternative:*
  `apply: tags: [always]`, which hands the loaded tasks whatever selection
  ran the include. Rejected: the 15 working includes name their role's tag,
  and a second convention would make a reader check which one a file uses.
  *Alternative:* `import_tasks` where possible. Rejected for one rule: most of
  the 26 loop over accounts or rows or depend on a registered value.
- **D2. The check is a function and a test, not a gate step.**
  `LagrangeHost.Playbook.untagged_includes(dirs)` walks each roles
  directory `package_dirs/0` returns, reads every `tasks/*.yml` (blocks,
  `rescue` and `always` included), and returns `{file, line, role}` for each
  include whose `apply.tags` names none of the role's tags. A role with no
  row in any `roles.exs` (one that is only reached by `include_role` from
  another role) is checked against the tags of the roles that include it.
  `test/role_include_tags_test.exs` asserts the list is empty for the
  shipped directories (S2) and names a fixture's include (S1). The
  enforcement is that test, run by each package suite at `precommit` and
  `prepush`.
- **D3. The premise is pinned.** S3 runs a two-file fixture role by
  `import_role` tagged `fixture` under `--tags fixture`, once with
  `apply:` and once without, with the `ansible-core` pin the local plays use
  (`LagrangeHost.LoopHostCase.play/5`). If a later `ansible-core` passes tags
  into includes by itself, S3's "without" half turns red and the rule can be
  revisited.
- **D4. The steward check is written in `main.yml`.** Right after the
  steward's include, a `stat` of `{{ lagrange_steward_checkout }}/.git` and
  an `assert` run when `lagrange_steward_enabled`. The assert fails when the
  checkout is missing and `lagrange_steward_mirror_head` is undefined, that
  is when no task of `steward_checkout.yml` ran, with a message naming the
  checkout, `ansible_run_tags` and `ansible_skip_tags`. When the steward's
  tasks ran, their own outcome stands: today's warning for a mirror without
  the branch, or `deployment/FR-441`'s failure once that draft lands.
  *Alternative:* assert on the checkout alone. Rejected here: it would turn
  the pinned warning for a fresh mirror into a failure, which is FR-441's
  decision, not this change's.

## Risks / Trade-offs

- [A role reached only by `include_role` from another role holds its own
  include] -> D2 checks it against its includers' tags; none exists on the
  base (`confinement`'s one include is in `main.yml`, reached by the role's
  own import).
- [An `apply:` hands a tag to a task that set `never`] -> `never` still
  skips it unless asked; `apply` adds tags and removes none.
- [Converging after the fix runs tasks a `--tags loop_host` converge has
  skipped for days] -> that is the point; each task is idempotent and the
  first converge may report many changes once.

## Migration Plan

Land, then converge the dev server once with `--tags loop_host`. The
steward's checkout is cloned and compiled, and its next timer pass runs.
Rollback: revert; the next converge under the tag skips the included tasks
again, and the files it made stay.

## Open Questions

None.

## Reuse record

- `LagrangeHost.Playbook.package_dirs/0` and `manifest/1` for the roles
  directories and their `roles.exs`.
- `LagrangeHost.LoopHostCase.play/5` and its `ansible-core` pin for S3 and
  FR-445; it takes extra `ansible-playbook` args already.
- The 15 working includes as the pattern; `apply: tags:` is Ansible's own
  keyword.
- Considered and not used: `ansible-lint`, which has no rule for this and
  is not installed on the gate's path.

## Forward review

### Related changes

- `fix-three-loop-host-silences-found-on-1119` (draft, lane
  `loop-machinery-1119`): `deployment/FR-441` fails the converge when the
  steward's tasks run and cannot make the checkout; `coding-loop/FR-591`
  raises an item when no pass lands. With this change, a tag selection
  can no longer skip FR-441's checks.
- `steward-the-loop-host-by-a-written-policy`: owns the steward's tasks;
  their content is unchanged.

### Options

Two-way door: YAML keywords and one test.

### Load and time budget

The test parses the 171 tasks files once; well under a second. S3 and
FR-445 each run one local play.

### Complexity

Linear in the tasks of the shipped roles.

### Resource bounds

None.

### Recursion and re-entry

`untagged_includes/1` follows `block`, `rescue` and `always` lists; it does
not follow the include itself, since every file is read anyway.

### Failure and degraded mode

A YAML file that does not parse is a test failure naming it.

### Security and tenancy

More tasks run under a tag than before, each one the role already runs in a
full converge.

### Public interface

`LagrangeHost.Playbook.untagged_includes/1` (`@doc false`).

### Observability

The FR-445 failure message names the tag selection.

### Second and third step

A gatehouse step that runs the same walk on a product's own roles, once a
product ships one.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:88-90`,
`packages/lagrange_host/lib/lagrange_host/playbook.ex:673-679`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml:1-30`.
