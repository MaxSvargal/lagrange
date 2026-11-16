## Why

The `loop_host` role creates the account's logs directory (`~/loops/logs`, from
`lagrange_loop_logs_dir`) twice with different answers. `prepush.yml` and
`lane_gate.yml` make it mode 0755 with the account's own group. The task in
`repo.yml` that shares the checkout's directory with the loop group walks
`~/loops`, which includes `logs`, and sets the loop group, `g+rwX` and `g+s` when
the account has pool users. Every converge therefore flips `logs` between 0755
and 2775 and reports a change, and the live host sits at 2775 `dev1:resher`
after the last task. A converge that always reports a change hides real drift.

The first answer is `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/prepush.yml:30`.

## What Changes

- **One owner of the logs directory's state** (`deployment/FR-407`). When the
  account has pool users, the prepush and lane-gate tasks create the logs
  directory with `lagrange_loop_group` and mode 2775, the state the share task
  wants. Otherwise they keep 0755 and the account's group. The condition is the
  one `repo.yml` uses.
- The directories above the prepush and lane-gate clones (`~/prepush`,
  `~/lane-gate`) are outside the share task's walk and stay as they are.

## Non-Goals

- Changing what the share task shares or who may read the logs beyond what it
  already grants.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-407` (the logs directory's mode and group).
