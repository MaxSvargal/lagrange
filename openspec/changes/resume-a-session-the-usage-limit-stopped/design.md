## Context

A session is one agent CLI conversation: a loop slot's coder or reviewer turn, or a lane started as `claude -p` by a launcher. The usage limit stops either one mid-work. The loop already holds the account until the reset (`Lagrange.Loop.LimitHold`) and calls a refused turn again, but in a fresh session, and nothing resumes a lane.

## Goals / Non-Goals

Goals: every recorded session the limit stopped is resumed on the same session id at the reset, with a bound, and the operator sees what waits and what failed. Non-goals: see the proposal.

## Decisions

### D1. The record is a settings row per session

`Lagrange.Loop.Sessions` keeps each session as the settings row `session:<id>` (the store's `Setting`, as `LimitHold.observe/2` keeps use rows), a JSON map: `id`, `kind` (`coder`, `reviewer`, `lane`), `account` (the agent CLI configuration directory, as `LimitHold`), `user` (the Unix user it runs as, or none), `cwd`, `model`, `flags` (the argv after the prompt, without any session flag), `log` (or none), `state`, `resumes`, `resume_at`, `reset_at`, `reason` and `at`. No migration: the row is read and written whole.

- A slot turn is recorded by `Accounts` after each run, with its log none (its stream is in the process), kind from the request's role and state `limited` when the turn ended on a refusal.
- A lane is recorded by `mix lagrange.loop sessions add ID --kind lane --account DIR --cwd DIR --model M --log FILE [--as USER] [--flags TEXT]`, the call a launcher makes after its start. `--flags` is split on spaces.

### D2. The stop is read from the log's last line after the last marker

The pass reads the part of a recorded session's log after the last marker line (D3). When its last non-empty line holds the CLI's limit words (the regex `Stream.limit/1` uses for a result text) and `resets [Mon D, ]H[:MM]am|pm[ (Zone)]`, the reset is the first instant after the log's modification time whose wall time in Zone is that time (UTC when no zone is named). The zone's offset comes from `TZ=Zone date +%z` (a seam in tests); there is no time zone database in the release. A line with no reset reads as a reset `limit_wait` seconds after the log's modification time, as `LimitHold.guard/3` does.

### D3. The resume and the marker

When the session is `waiting` and the clock is past `resume_at` (the reset, or the account's hold end when later, plus `resume_margin_seconds`, default 120), the pass appends `[lagrange-loop] resume N of M of session ID at T; the usage limit line above is old` to the log, then starts `claude -p PROMPT --resume ID FLAGS --model MODEL` in `cwd`, as `user` through `sudo -n lagrange-as` when it differs from the pass's user, detached, stdin from /dev/null, stdout and stderr appended to the log. PROMPT is fixed: "Your usage limit has reset. Continue the task from where you stopped; do not redo steps that are done." The state becomes `resumed` with `resumes` + 1. A start that fails is state `resume_failed` with the reason. The marker makes the next read start after it, so the old limit line is never read as a new stop; a new limit line after the marker makes the session `waiting` again.

### D4. A slot turn resumes in the process

`LimitHold.guard/3` passes the refused turn to the next call. `Accounts.turn/3` makes that call on the refused session id (`request.resume`) with the continue prompt, while the session's `resumes` is under `session_resumes`; past that it starts a fresh session as today. The hold and its wait are unchanged.

### D5. The bounds

A session resumes at most `session_resumes` times (loop key, default 3), then it is `given_up`. A log whose read part has a line ending a lane (`NAME-DONE` or `NAME-FAILED`, or the words DONE or FAILED alone on a line) is `ended` and never resumed. An account held (`LimitHold.until/1`) past the reset moves `resume_at` to the hold's end.

### D6. Wiring and alerts

`HealthPass.run/2` runs `Sessions.pass/1` before its findings: the `lagrange-health` timer already runs it every 2 minutes, so no process is added. `Sessions.findings/1` adds `session:waiting:ID` (kind, account, reset, log) and `session:failed:ID` (`resume_failed` or `given_up`, with the reason). They resolve as every alert does when the state leaves.

## Risks / Trade-offs

- The limit line's wording is the CLI's, not a contract. A line the reader does not match is not resumed, which is today's state; the alert does not fire either. The regex is shared with `Stream.limit/1`, so one fix covers both.
- A wall time with no date is read as the first one after the log was written. A log rewritten after the stop moves that point; the marker and the 5-hour window keep the error under one window.
- A resumed lane with a wrong flag set fails at once and shows as `resume_failed`; the count bound keeps a loop of failing resumes to N.
- The pass runs as the steward. It resumes a lane of another account only through `sudo -n lagrange-as`, the route slot turns already take (`coding-loop/FR-240`); a host whose sudoers does not grant it to the steward gets `resume_failed` and its alert.

## Evidence

0. This lane itself (2026-11-29): lane `lglaneresume-1129` on the dev1 account stopped at 04:10Z on the dev1 weekly limit (resets 2026-12-03) with uncommitted work. No resume could help it: the account's own window was spent for days. The work was salvaged by hand as a tarball and continued by a new lane on dev2. This is the case `FR-1886` leaves to a person (the account is held past any reasonable wait) and `coding-loop/FR-912` (move to another account) is for; the alert of `FR-1887` names it instead of letting it sit unseen.

1. Lane logs on dev1, 2026-11-29: `grep -h "hit your" ~/lanes/*.log` prints 24 lines of the form "You've hit your 5-hour limit - resets 11:10pm (Europe/Moscow)".
2. `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:133`: `guard/4` calls the same closure again after a hold, with no session passed.
3. `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:97`: `turn/3` builds that closure from the original request (`request.resume` as given).
4. `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:191`: the argv takes `--resume` when `request.resume` is set.
5. `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:162` and line 198 of the same file: the limit words and the reset are read from stream events only.
6. `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:52` (`run/2`) and `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:308` (account findings): no session finding.
7. `packages/lagrange_loop/lib/lagrange/loop/config.ex:159`: `limit_wait:`, the loop key the two new keys sit beside.
8. `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:273`: no `sessions` verb.
