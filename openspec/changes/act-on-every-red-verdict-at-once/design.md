## Context

See proposal.md, Why. The host gate scripts already end in a file: the
`loop_host` role's `lagrange-prepush` writes `PREPUSH_LOGS/prepush-SHORT.exit`,
`lagrange-green` writes `MIRROR/lagrange-green-full` and, on red,
`MIRROR/lagrange-green-failed`, and `lagrange-serve` exits 1 after a rollback
(`deployment/FR-346`). `Gatehouse.Events` already appends JSON lines under
4 KiB to a per-checkout file (`verification/FR-1127`, `FR-1128`), and
`Gatehouse.Verdicts` keys verdicts by tree (`testing/FR-1033`). The
alerting role's `product-alert` sends to Telegram and pings a healthchecks
dead-man check (`deployment/FR-044` to `FR-048`, `FR-213`), but only on
product hosts. `Lagrange.Loop.Inbox.alert/3` runs the product's `on_wait`
command once per key.

## Goals / Non-Goals

**Goals:** a red verdict is seen within a minute and acted on by a written
rule; no person or agent polls an exit file; a missed reaction is itself
announced.

**Non-Goals:** a general event bus; cross-host aggregation (each loop host
has its own stream); changing the gates' verdicts.

## Decisions

- **D1. One append-only JSON-lines file per host, written by a small host
  command.** `lagrange-verdict` (shell, installed by `loop_host`) writes one
  line under 4 KiB with a single `O_APPEND` write, so lines from two
  writers never interleave (POSIX keeps a write under `PIPE_BUF` whole). The
  file lives in a host directory owned by a `lagrange-loop` group with mode
  2775, so every loop account appends and reads it, and no account can
  rewrite another's rows: the file is append-only by `chattr +a`.
  *Alternative:* per-account streams merged by the reader. Rejected: the
  idle check needs one view of the host, and two accounts' runs share the
  host's seats. *Alternative:* `Gatehouse.Events` per checkout. Rejected:
  host runs happen in throwaway seats whose checkouts are cleaned.
- **D2. A row id makes writes idempotent.** The id is
  `GATE:SHA:RUN` (RUN is the systemd unit's invocation id). The reader drops
  a second row with a seen id, so a writer that retries after a timeout is
  harmless.
- **D3. Lost runs are found at boot, not guessed.** Each gate script writes
  a `started` row first. A `lagrange-verdicts-boot.service` (oneshot,
  `After=local-fs.target`) writes `lost` for each `started` id with no end
  row and names the boot id (`journalctl --list-boots`).
- **D4. Push, not poll.** A systemd `.path` unit with `PathModified=` on the
  stream starts `lagrange-react` on each change; the reactor reads from its
  saved cursor (the last acted row id) to the end. `lagrange-verdicts
  --follow` is `tail -F` from a row id, for the orchestrator's Monitor.
  *Alternative:* the watch tick. Rejected: RESHER's row has `watch: false`,
  and a tick adds its period to every reaction.
- **D5. Classification is conservative.** `load` needs all of: every failed
  step failed by timeout (the failures file of `gates/FR-020` carries the
  kind), host load at the end above `GATEHOUSE_HOST_HEAVY_RUNS` turns, and a
  first run for that commit and gate. Anything unreadable is `code`. A wrong
  `load` costs one rerun; a wrong `code` costs a fix lane that finds no fault
  and hands back, which the item then shows. A rerun is never repeated
  (Chromium CQ retries the same shard once; a pass on retry is a flake).
- **D6. `env` comes from the preflight's exit.** The preflight of draft
  `fail-a-gate-in-seconds-on-a-missing-input` exits 75 (`EX_TEMPFAIL`) and
  names the missing input and its repair command; `exit 127` and the mix
  "dependency is not available" line also count. The hold blocks new runs of
  that repository until the repair command reports success.
- **D7. Fix lanes are capped.** One open fix lane per commit and gate, and
  no more than the orchestrator's WIP limit. A fix lane is started by
  `mix gatehouse.lane.new` (draft `start-and-hand-back-a-lane-by-command`)
  with the failure item as its brief.
- **D8. The alarm reuses the alerting role.** `loop_host` installs the
  alerting role's send script and a healthchecks check per host. The alarm
  key is the row or item id; the hourly repeat and the clear are state in the
  reactor's cursor file. A lost notification is covered twice: the send
  retries three times with backoff, and the hourly repeat sends again.

## Edge cases

- **Concurrent verdicts:** D1 and D2. Two rows for one commit and gate (a
  rerun racing the first run's late row) are both kept; the reactor acts on
  the newest row by end time.
- **Host reboot mid-run:** D3; a `lost` row is rerun once (FR-355).
- **Stale mirror:** a row carries its base commit; a red row whose base is
  older than the mirror's main is still acted on, and the fix lane starts
  from the mirror (draft `judge-every-verdict-against-the-mirror`).
- **Partial batch:** a batch prepush row lists its lanes; bisection is the
  landing's job (draft `land-a-batch-in-one-command`), not the reactor's.
- **Wrong classification:** D5.
- **Notifications lost:** D8; the dead-man check covers a dead reactor.
- **Reactor crash mid-action:** the cursor moves only after the action is
  recorded; an action keyed by row id is not repeated (FR-355/S1).

## Reuse record

- `Gatehouse.Events` (line shape under 4 KiB, `verification/FR-1127`): the
  row format follows it; the file does not (D1).
- `Gatehouse.Verdicts` (`testing/FR-1033`): the reactor writes a green
  rerun into it so a later prepush of the same tree is skipped.
- The flake ledger and `step_flake` event (`testing/FR-1083`): written for a
  green rerun.
- `Lagrange.Loop.Inbox.open/2` and `alert/3`: items and the `on_wait`
  command, keyed as today.
- The alerting role's send and healthchecks ping (`deployment/FR-044`).
- `report-every-failure-in-one-run` (`gates/FR-019`, `FR-020`, `FR-022`):
  the failures file gives the failed steps and their kind.
- `restart-a-loop-that-crashed-on-the-platform` (`coding-loop/FR-324`): its
  crash class is written as a loop row here, not reimplemented.

## Risks / Trade-offs

- [A flood of red rows after a bad landing] -> one item and one fix lane per
  commit and gate; the alarm is per key, hourly.
- [`chattr +a` on a file system that lacks it] -> the role checks and falls
  back to mode 0664 with the reader refusing rewritten rows by a running
  hash in each row.
- [A rerun hides a real race] -> the green rerun is written to the flake
  ledger with an owner and expiry; it is not silent.

## Migration Plan

Install the writer, reader, boot and path units by `mix host.converge`
behind the `lagrange_verdicts: true` row flag, first on staging. Rollback is
the flag off: the scripts' exit files remain as today.
