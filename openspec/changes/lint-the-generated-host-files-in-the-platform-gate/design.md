## Context

`LagrangeHost.Playbook.derive/7` returns the product's host tree as a map
of relative path to content: `site.yml`, `group_vars/all/allocation.yml`
when the inventory has tenants, `group_vars/all/extensions.yml`, the
variables files and the loop's. `mix lagrange.host.playbook` writes it.
`LagrangeHost.lint/2` builds the pinned `uvx ansible-lint` command a
product's `mix host.lint` runs. Lagrange's `ansible_lint` step runs
`ops/scripts/ansible-lint.sh` over the packages' roles only.

Reuse record: `derive/7`, `LagrangeHost.lint/2`'s command and pins, the
`site_cohost` fixture, the platform `.ansible-lint` at
`packages/lagrange_host/priv/ansible/.ansible-lint`. New: one test and
fixture rows.

## Decisions

### D1 The fixture

`site_cohost` grows what makes every generated file appear: two tenants
with domains (allocation), one extension (extensions.yml), a loop play
and one product role. The test asserts the rendered map holds each
generated path the playbook module names, so a new generated file the
fixture does not reach fails the test before the lint runs.

### D2 The lint

The test writes the map into its tmp dir next to the packages' roles
path and runs the command of `LagrangeHost.lint/2` with `-c` set to the
platform `.ansible-lint`, `--parseable`, over the rendered `site.yml`
and `group_vars/`. It excludes nothing it rendered. Each output line
becomes an assertion message naming the file, the rule and the line.

### D3 Where it runs

The test carries `@moduletag :local_play`, as `host_lint_test.exs` does,
since it needs `uv`. The `ansible_lint` gate step runs it after the
roles' lint, so it runs on every change the step reads: the roles and
`packages/lagrange_host/lib`.

## Enforcement

`deployment/FR-1945/S1` and `S2`, run by the `ansible_lint` step.

## Risks

- A platform `.ansible-lint` rule that a product's config does not skip
  can still fail a product; the metric counts that.

## Open questions

None.
