## Why

A prepush on a check host is a bundle of the lane's tree piped over SSH to
`lagrange-lane-gate REPO prepush`, and the run lives exactly as long as that
SSH session. Since `deployment/FR-446` the seat stops a run whose client has
been gone for `LANE_GATE_ORPHAN_S` (300 s), which is right for a lane whose
session ended, but on 2026-11-20 every prepush the orchestrator started from
the Mac against 178.172.172.255 died with the Mac's network: a 20-minute
prepush does not survive a Wi-Fi handover. The orchestrator then wrote a
wrapper on the dev server, started it with `setsid nohup`, and polled its log
by hand, once per run. The run's life is the SSH session's in
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:153`
(its `client_here` watchdog), and `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:395`
streams a run only while its `ssh` lives.

Nothing on the workstation names such a run either: there is no command that
starts a remote gate on a chosen seat, and the only record of its outcome is
the SSH session's exit status, so a run whose client left is a run whose
verdict is lost.

## What Changes

- **A detached run** (`deployment/FR-482`). `lagrange-lane-gate REPO GATE
  --detach < BUNDLE` keeps the bundle in a run directory, starts the entry
  itself as a `systemd --user` unit of its own, waits for its seat line or
  refusal, prints it with `lane-gate: run ID of REPO detached` and exits 0
  (or the refusal's exit). The detached entry claims, joins and runs exactly
  as an attached one, with every rule of `deployment/FR-446` to `FR-448`
  except one: it is its own client, so it is never stopped as hung up. The
  wall time of `deployment/FR-448` still bounds it. Attached runs are
  unchanged.
- **Attach and status by id** (`deployment/FR-483`). `lagrange-lane-gate
  REPO attach ID` copies the run's log from its start, follows it to the
  end and exits with the run's status; `lagrange-lane-gate REPO status ID`
  prints its state. Both print one line `lane-gate: run ID of REPO, gate
  GATE, tree TREE, STATE` (`running`, `exit N` or `lost`), attach once
  first and once at the end. A client that leaves an attach only ends its
  copy. Run directories older than 7 days are removed at the next detach.
- **The workstation side** (`testing/FR-1446`). `mix gatehouse.remote GATE
  [REF] [--seat NAME] [--detach]` bundles REF (by default the clean HEAD,
  else the working tree as `Gatehouse.HeavyRun.Remote.run/2` does) for a
  seat of `Gatehouse.HeavyRun.Remote.seats/1` (the first unless named) and
  runs it attached, or detached, printing the id and the attach command.
  `mix gatehouse.remote attach ID` and `status ID` ask the seat. When either
  reads an ended run's `exit N`, it records the verdict beside the tree in
  `Gatehouse.Verdicts` (`gate` the run's gate, `status` `ok` or `failed`,
  `seat` and `run`), once per run, and a green prepush of the clean HEAD's
  tree also records its pass for the push hook (`Gatehouse.Gates.record_commit/3`).
  A lost connection during an attach prints that the run goes on and the
  command to attach again, and records nothing.

## Non-Goals

- Changing `deployment/FR-446` for attached runs: a lane whose session
  ended still frees its seat after the orphan time.
- Routing a detached run through the local heavy queue
  (`queue-heavy-runs-and-wait-on-them-by-id`): that queue orders this
  machine's runs and routes them to a seat while its holder stays attached.
  A detached run is an explicit run on a named seat; its id is the seat's.
- Streaming from the middle of a log: attach copies from the start, as a
  join of `deployment/FR-447` does.
- Syncing verdicts a seat recorded on its own side
  (`record-one-verdict-per-tree`, `gates/FR-050`). The client records what
  it reads; that change's store replaces `record_commit/3` when it lands.
- `lagrange-prepush` on the dev server, which already runs detached with a
  log and an exit file.

## Overlap

- `queue-heavy-runs-and-wait-on-them-by-id` gives ids to the local queue's
  runs, not to a seat's; nothing there survives the holder's SSH.
- `end-a-lane-gate-run-when-its-client-hangs-up` is the rule this change
  exempts detached runs from; its attach (`deployment/FR-447`) is reused.
- `run-loop-checks-on-a-check-host` edits the same entry (the `heavy` verb
  and the seat clone's fetch) and `Remote.seats/1`; this change edits
  neither region.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-482` and `deployment/FR-483`.
- `testing`: adds `testing/FR-1446`.

## Impact

- lagrange_host: the `loop_host` role's `files/lagrange-lane-gate`; a new
  test `test/loop_host_lane_gate_detach_test.exs`.
- gatehouse: `Gatehouse.HeavyRun.Remote` (bundle of a ref, detach, attach,
  status, verdict record) and a new `mix gatehouse.remote`; a new test
  `test/mix/tasks/gatehouse_remote_test.exs`.
- A converge of each check host installs the new entry.
