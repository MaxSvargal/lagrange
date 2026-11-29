## Why

The owner, 2026-11-28 (translated): "Automate the processes; nothing may live only in a session."

The train queue that lands every Lagrange and RESHER branch is a 2172-line shell script, `/home/dev2/orch/trainq.sh` on 130 (owned by dev2, sha256 `7aa30e31d2ed...`). It has its own daemon, MAXGATES=2, the cheap check with the approve list, the rehearsal set, the hotfix mode, PIPE-VOID, the culprit split, fix-forward items and the hourly build sweep. It is in no repository, has no tests, and no role installs it; its daemon is started by hand and its waiter is a script in the orchestrator's session. Its own header calls it a stopgap until `keep-one-train-in-flight` lands (line 4 of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`, the tracked copy this change adds).

The approved and draft changes that move its verbs into the platform's land queue (`land-a-hotfix-through-the-land-queue-and-retire-the-train-bridge`, `carry-the-train-bridges-verbs-into-the-land-queue`, `keep-one-train-in-flight`) are unbuilt; until they are, every landing depends on a file and a process nobody tracks, and a stopped daemon or a red nobody follows is seen only when a person reads `events.log`. See design.md, Evidence.

## What Changes

- **`deployment/FR-1624`: the train queue is tracked and runs as a unit.** The script moves unchanged into the loop_host role's files as `lagrange-trainq` (one added shellcheck directive line, one comment that cited an id no spec holds names its lane instead, two kills of a process tree send to each pid after testing it positive, and two checks find an app directory without naming a product layout). The role installs it with `lagrange-trainq.service`, a system unit run as the queue's account (`lagrange_trainq_account`, dev2 on 130) with its state directory where it is today (`~/orch/trainq` of that account), `KillMode=process` so a restart leaves the trains it started running, and `lagrange-trainq.timer`, which starts it again whenever it is not running. A shell test harness in `packages/lagrange_host/test/loop_host_trainq_test.exs` covers `add`, `priority`, the hotfix dry run (`TRAINQ_DRY`), `status` and the event line formats in a sandbox (`TRAINQ_SIM`).
- **`deployment/FR-1625`: the health pass reads the queue's state.** A root collector, `lagrange-health-trainq`, run by the health service beside the units collector, writes the unit's state, each repository's queued count, oldest entry and slots, and the tail of `events.log` into the health directory.
- **`coding-loop/FR-1671`: the health pass alerts on a stopped or stuck queue.** It finds `trainq:unit` when the unit is not active, `trainq:idle:REPO` when entries have waited over 30 minutes with no train, and `trainq:red:REPO:NAME` when a `RED` or `HOTFIX-RED` line is over 60 minutes old and no later line of its repository follows it up. Each is an alert item of `coding-loop/FR-1617`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1624` and `deployment/FR-1625`.
- `coding-loop`: adds `coding-loop/FR-1671`, a check of the health pass of `coding-loop/FR-1616`.

## Non-Goals

- The platform's own train: the verbs move into `mix gatehouse.land` through the changes named above (design.md, D1); this change neither restates nor reorders them, and the tracked script is retired with the bridge (`coding-loop/FR-1629`).
- Converging 130: the orchestrator converges the host and stops the hand-run daemon; the unit's start exits 0 while that daemon holds the queue's lock.
- The companion files the script calls in `~/orch` (`lgtrain.sh`, `lgtrain-gate.sh`, `rehset.sh`, `rehset.exs`, `buildcopy.exs`, `trainq-send.sh`): later tasks of this change (tasks.md, 4.x).

## Metric

- Parts of the train queue outside any repository: 7 files (the script and the six companions) and a daemon started by hand 20 times from 2026-11-24 to 2026-11-28 (`DAEMON start` lines of `events.log`). Target after this slice: 6 files, 0 hand starts; after tasks 4.x: 0 files.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/`: `files/lagrange-trainq`, `files/lagrange-health-trainq`, `tasks/trainq.yml`, `templates/lagrange-trainq.service.j2`, `templates/lagrange-trainq.timer.j2`, edits to `tasks/main.yml`, `tasks/health.yml`, `templates/lagrange-health.service.j2`, `defaults/main.yml`.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass/trainq.ex` (new), `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` (three limits, one call).
- Tests: `packages/lagrange_host/test/loop_host_trainq_test.exs`, `packages/lagrange_loop/test/lagrange/loop/health_pass_trainq_test.exs`.
