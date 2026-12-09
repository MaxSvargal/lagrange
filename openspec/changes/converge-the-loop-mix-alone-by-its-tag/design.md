## Context

See proposal.md, Why. Ansible tags select tasks; `always` tasks of each role still run. `--tags lane_gate` (`deployment/FR-477`) set the pattern.

## Decisions

- **D1. Tag the import, not each task.** `import_tasks: nobuild.yml` and `import_tasks: health.yml` in `main.yml` carry `tags: [loop_mix]`, which static imports pass to every task inside.
- **D2. No new role.** The tasks stay where they are; only the selection changes.

## Forward review

### Related changes

- `deployment/FR-477` (tag-scoped converge, archived): the same mechanism.
- `decide-the-loop-host-mix-route-in-elixir`: its install task joins the tag.

### Options

Two-way door: removing the tags restores the full converge as the only route.

### Load and time budget

The tagged converge evaluates two task files and the `always` tasks; target under 90 s on 217.

### Complexity

Two tag lines.

### Resource bounds

n/a: no runtime resource.

### Recursion and re-entry

n/a: one play run.

### Failure and degraded mode

A tagged run that fails leaves the previous files in place, as a full converge does.

### Security and tenancy

None new: the same tasks, run with the same hardening flag.

### Public interface

The tag `loop_mix` of `mix host.converge --tags`.

### Observability

The plan note names the roles the tag selects, as for any tag.

### Second and third step

Tag the other loop_host task files a hotfix commonly touches.
