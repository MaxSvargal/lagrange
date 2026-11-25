## Why

Two leaks of work the loop never sees.

**A push to the wrong mirror is accepted.** The approved fleet file
derives each host's forwards from rows that list the products a host holds
(`packages/lagrange_host/lib/lagrange_host/fleet.ex:135`), but it does not
say which host's loop runs a product, and no mirror refuses a push.
`mix gatehouse.lane.push` pushes to whatever URL the remote `server` names
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:14`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:104`).
The mirror hooks only forward after a push
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml:161`).
On 2026-11-22, 13 commits and two approvals were pushed to
`loop@217.194.148.240`; the push succeeded, and the loop, which reads
`dev1@130.17.17.61`, saw none of them until they were pushed again there.
The approved `cut-the-orchestrators-load-found-on-1122` makes a push read
back the ref the remote holds (`coding-loop/FR-761`); that read-back
succeeds on the wrong mirror too.

**A coder turn that edits nothing runs to its wall.** The runner records
whether a turn edited (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:122`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2037`) and the daily
figure counts turns with no edit
(`packages/lagrange_loop/lib/lagrange/loop/status.ex:79`), but nothing
ends such a turn early or says why it made no edit. The status of
2026-11-21 read: 56% of 39 coder turns made no edit, and 91% of gate time
was not green.

## What Changes

- **`deployment/FR-557`: the fleet names each product's loop mirror.** A
  fleet row may list `loops:`, the products whose loop runs on it (default
  every product of a `loop` row). The fleet derives, per host and product,
  whether this mirror is the loop's or which URL is, refuses a product with
  two loops, and `mix host.fleet mirrors` prints the registry. The loop
  host role writes it to each host as `/etc/lagrange/mirrors`.
- **`coding-loop/FR-781`: a mirror that is not the loop's refuses work
  pushes.** A `pre-receive` hook on such a mirror refuses a push of
  `lane/*`, `person/*`, `draft/*`, `land/*` or `loop/*` that is not a fleet
  forward, naming the loop's mirror URL and the `git remote set-url` line
  that fixes it. `mix gatehouse.lane.push` and the person push print that
  line last.
- **`coding-loop/FR-782`: a coder turn with no edit ends early with a
  cause.** A coder turn that has made no edit after `no_edit_minutes`
  (default 20) is halted and classified from its tool results:
  `load_timeout`, `compile_failure`, `not_owner`, `missing_tool`,
  `conflict` or `no_progress`.
- **`coding-loop/FR-783`: the daily figures count each cause.** The
  `gate_spend` day and its status line count no-edit turns per cause and
  the turns ended early.

## Non-Goals

- The forward chain, seats and authorized keys of the fleet:
  `describe-the-host-fleet-in-one-file` (`deployment/FR-478` to
  `deployment/FR-481`). This change adds `loops:`, the registry and a hook.
- Reading back the pushed ref: `coding-loop/FR-761`.
- What the runner does after a load red, a base conflict or a wait:
  `coding-loop/FR-756` (approved `cut-the-orchestrators-load-found-on-1122`)
  and draft `automate-the-orchestrators-routine-found-on-1123`
  (`coding-loop/FR-765`, `coding-loop/FR-766`). An early-ended turn takes
  those paths by its cause; this change only ends it and names the cause.
- The gate-time and no-edit figures themselves: `coding-loop/FR-527`.
- Blocked notes and their kinds: `tell-the-coder-what-is-not-a-blocker`
  (`coding-loop/FR-777` to `coding-loop/FR-780`), drafted with this one.
- Faster turns and gates: draft branch `draft/perf-platform-1123`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-557` (added).
- `coding-loop`: `coding-loop/FR-781` to `coding-loop/FR-783` (added).

## Assumptions

- Every mirror that people push to is a fleet host converged with the
  role; a mirror outside the fleet cannot refuse.
- A fleet forward arrives through the fleet key of `deployment/FR-478`,
  whose forced command can set an environment variable for the hook.

## Consumers

- Lagrange: its loop on `dev1`, mirrors on 130.17.17.61 and on
  `loop@217.194.148.240`; the measured case of both halves.
  Cost: one row key, one hook, one turn timer, one figure.
  Escape hatch: `loops:` set to every product keeps today's acceptance;
  `no_edit_minutes: none` keeps today's turns.
- RESHER: its loop on `dev1` (`/home/dev1/loops/resher`) and its mirror
  `/srv/git/resher.git` on 130.17.17.61.
  Cost: none until it moves its pin; then the same.
  Escape hatch: the same.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Work pushes accepted by a mirror the loop does not read | 13 commits and 2 approvals on 2026-11-22 | 0 |
| Coder turns with no edit | 56% of 39 (status of 2026-11-21) | each one ended by `no_edit_minutes` and classified |
| No-edit turns with a named cause in the daily figures | 0 | all |
