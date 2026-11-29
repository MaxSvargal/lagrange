## Why

The owner directed on 2026-11-28 (translated): automate the processes in the platform, with alerts, instead of steps that live in one session. On 2026-11-28 and 2026-11-29 lanes ran as `claude -p` sessions on the loop host 130 (accounts dev1 and dev2) and stopped mid-work with the agent CLI's line "You've hit your 5-hour limit - resets 11:10pm (Europe/Moscow)" (24 such lines in the lane logs of `~/lanes` on dev1, 2026-11-29). Only a bridge script in the orchestrator's own session resumes them: it finds the session file by the brief's first line and runs `claude -p --resume ID 'Your usage limit has reset. Continue ...'` with the old model and flags, appending to the lane's log. The stopped lanes waited 30 to 90 minutes for it, and the bridge ends with the orchestrator's session.

What the platform has today:

- A loop turn refused by a limit is held and called again by `Lagrange.Loop.LimitHold.guard/3` (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:133`), through `Lagrange.Loop.Accounts.turn/3` (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:97`). The new call is a fresh session: the refused session's context is lost, and nothing records that the turn waits on a reset.
- The refusal and its reset are read from a turn's stream only (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:162`); a lane's plain-text log is read by nothing.
- The agent CLI argv already takes `--resume SESSION` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:191`).
- The health pass alerts an account whose limit is spent (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:308`, `coding-loop/FR-1658`), not the sessions that wait on it.

Open changes read first, so this one extends them:

- `launch-within-the-account-window` (approved 2026-11-29, `coding-loop/FR-1876` to `FR-1878`, unbuilt) defers a launch the window cannot hold. It does not resume a session that a limit stopped anyway (a window read is stale between events).
- `start-a-due-lane-on-an-account-with-headroom-and-move-it-on-a-limit` (approved, `coding-loop/FR-912`, unbuilt) moves a limited lane to another account under a `lane_move` grant. This change resumes on the same account when no move is made (no grant, no account with headroom, or a slot turn).
- `start-a-lane-agent-on-a-host-from-a-brief` (approved, `coding-loop/FR-830`, `FR-831`, unbuilt) records a lane start in `lanes.tsv`; this change gives the loop its own record that such a start, or any launcher, adds to.
- `resume-a-loop-a-watch-restart-orphaned` (open, `coding-loop/FR-015`) starts a whole loop again from its branch after a watch restart ended it. This change is the same idea one level down, for a session a usage limit stopped: it extends that change's resume-not-redo rule to a single agent CLI session, and does not touch a loop's own start rules.
- `alert-the-orchestrator-when-an-automaton-fails` (on main, `coding-loop/FR-1616`, `FR-1617`): the health pass and its alert items, which this change adds two findings to and runs its resume step from.

## What Changes

- **`coding-loop/FR-1884`: the loop records each session it starts.** A slot coder or reviewer turn, and a lane launched through the platform (`mix lagrange.loop sessions add`), is one record with its id, kind, account, user, cwd, model, flags and log path. `mix lagrange.loop sessions` lists them.
- **`coding-loop/FR-1885`: a session the usage limit stopped is resumed at the reset.** When a session's log ends on the agent CLI's limit line, the loop reads the reset time from it and, at the reset plus a margin, writes a marker line into the log and resumes the same session id with the same flags and a fixed continue prompt, its output appended to the same log. A slot turn the limit refused is called again on its refused session with the continue prompt, not on a fresh one.
- **`coding-loop/FR-1886`: resumes are bounded.** At most `session_resumes` resumes per session (a loop setting, default 3). A session whose log ended on a DONE or FAILED line is never resumed; one whose account is still held past the reset waits for the hold.
- **`coding-loop/FR-1887`: the health pass names the waiting and the failed.** One alert item per session waiting on a reset and one per resume that failed or ran out of resumes, resolved when the state clears.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1884` to `coding-loop/FR-1887`.

## Non-Goals

- Moving a session to another account (`coding-loop/FR-912`).
- Deciding whether a launch fits the window (`coding-loop/FR-1876`).
- Starting lanes (`coding-loop/FR-830`): a launcher only adds its session to the record.
- A new process or timer: the resume step runs inside the health pass, which the `lagrange-health` timer runs every 2 minutes (`deployment/FR-1616`).

## Metric

- Minutes a limit-stopped lane waits past its reset: 30 to 90 on 2026-11-28/29 (orchestrator bridge). Target: at most the margin plus one health period (about 4 minutes).
- Lane resumes run by a session-only script: all of them today. Target 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/sessions.ex` (new): the record, the log reader, the resume step and the findings.
- `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex` and `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`: the refused slot turn is called again on its session.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`: runs the resume step and adds the two findings.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex`: the loop keys `session_resumes:` and `resume_margin_seconds:`, beside `limit_wait:`.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` and `packages/lagrange_loop/lib/lagrange/loop/mcp.ex`: the `sessions` verb.
- Tests: `packages/lagrange_loop/test/lagrange/loop/sessions_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `Sessions`, `LimitHold`, `Accounts`, `HealthPass` and `Config`.

## Consumers

- The orchestrator and the steward on the loop host, through `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`.
  Cost: one tail read of each recorded session's log per health pass, and one resumed `claude -p` per reset.
  Escape hatch: `session_resumes: 0` resumes nothing and keeps the alerts.
- The loop's slot turns, through `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`.
  Cost: a resumed turn carries the refused session's context.
  Escape hatch: after `session_resumes` resumes a refused turn starts a fresh session, as today.
