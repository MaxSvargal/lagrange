## Why

`mix host.converge` checks the inventory's allocation, ports and loop pins
before Ansible runs
(`packages/lagrange_host/lib/mix/tasks/host.converge.ex:93`,
`packages/lagrange_host/lib/mix/tasks/host.converge.ex:100`), and reports
the converge `ok` when `ansible-playbook` exits 0
(`packages/lagrange_host/lib/mix/tasks/host.converge.ex:153`). Nothing
checks that a variable the host repository sets is read by anything.
Ansible ignores an unread variable silently.

On 2026-11-23 the host repository `check-host-178` set
`lagrange_loop_lane_gate_budget` (cores 26 to 34) to give the lane gate a
core budget. The pinned `lagrange_host` roles read no such variable: the
lane gate's settings stop at `lagrange_loop_lane_gate_floor`
(`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:151`),
and the name appears only in the design of the approved, unimplemented
`bound-a-heavy-runs-schedulers-by-its-budget`
(`openspec/changes/archive/2026-12-29-bound-a-heavy-runs-schedulers-by-its-budget/design.md:67`).
The converge exited 0, so the host looked bounded and was not. The roles
already treat one family of such names, the old `axonn_` prefix, by name
(`packages/lagrange_host/priv/ansible/roles/base/tasks/old_names.yml:5`);
every other unread name passes.

## What Changes

- **`deployment/FR-555`: a converge refuses a `lagrange_` variable no role
  reads.** Before Ansible runs, `mix host.converge` (also with `--check`
  and `--dry-run`) lists every `lagrange_` variable the inventory sets for
  the hosts it converges and refuses when one is named by no file of the
  pinned Lagrange's roles or generated playbook, naming the variable, the
  file and line that set it, and the closest names the roles do read.
- **`deployment/FR-556`: a setting that waits for a change says so.** A
  host repository may list a variable under `pending_settings:` in
  `ops/host.exs` with the change that will read it; the converge then
  warns, naming the change, and refuses again once that change is no longer
  open in the pinned Lagrange.

## Non-Goals

- Implementing `lagrange_loop_lane_gate_budget`: approved
  `bound-a-heavy-runs-schedulers-by-its-budget`.
- The old `axonn_` names: `old_names.yml` maps them; they keep working.
- Checking nested keys of a read variable (for example a row of
  `lagrange_loop_repos`): a role reads the variable, and a row's keys are
  checked where a role validates the row.
- A product's own variables without the `lagrange_` prefix.
- Gate compile routing, disk and load: draft
  `automate-the-orchestrators-routine-found-on-1123`; platform speed: draft
  branch `draft/perf-platform-1123`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-555`, `deployment/FR-556` (added).

## Assumptions

- Every variable a role reads appears by its full name in a file under the
  roles or the generated playbook. The one dynamic read, `varnames
  '^axonn_'`, reads only old names, which are outside the check.

## Consumers

- Lagrange: the host repositories of its fleet (`dev1`'s loop host,
  `check-host-178`); each converge runs the check.
  Cost: one scan of the roles of the pinned revision per converge.
  Escape hatch: `pending_settings:` per variable, with its change.
- RESHER: converges its hosts with `lagrange_host`.
  Cost: none until it moves its pin; then the same check.
  Escape hatch: the same.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Converges that exit 0 with a `lagrange_` variable no role reads | 1 seen on 2026-11-23 | 0 |
| Unread settings reported with the file and line that set them | 0 | every one |
