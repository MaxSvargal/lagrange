## Context

`Lagrange.Loop.Accounts.turn/3` runs a coder turn on one account of the
pool under the limit holds of `coding-loop/FR-013`. When a turn returns
`{:error, Cli.not_signed_in()}` on a pool account (one with `slots`), it
places a hold on that account whose reason is `LimitHold.signed_out/1`
for `limit_wait` seconds (1800 by default, `Config`) and tries the next
account. `take/4` answers `:signed_out` when every candidate has such a
hold, and `signed_out/2` then notifies `{:none_signed_in, names, text}`
and returns `{:error, text}`.

`Runner.turn_attempt/4` turns that `{:error, _}` into `harness_fault`, a
parked-by-fault task run (`ask: "harness fault: ..."`) and `:failed`.
`limit_notify/2` records a `limit_hold` event of kind `none_signed_in`
and opens an inbox notice. `Watch.decide/2` lists a change whose newest
loop ended `failed` or `stalled` in `waiting` with "the watch does not
start it again" (`ended/3`).

`Agent.Stream.not_signed_in?/1` is true for a result event with
`is_error` and "Not logged in" in its text, or for any event whose
`error` is `authentication_failed`.

Incident timeline, 2026-11-13, dev1@130.17.17.61: converge 09:44Z; every
coder turn on dev1 and dev2 not signed in from about 09:55Z; three loops
`failed` (exit 20); passing one-turn `claude -p` probes on both
accounts, with and without `CLAUDE_CONFIG_DIR`, about twenty minutes
later.

## Decisions

### D1. All signed out is a wait, not a fault

`take/4` keeps answering `:signed_out`, but `attempt/4` no longer
returns an error for it. It notifies `{:none_signed_in, names, text,
until}` once, then waits until the earliest sign-in hold lifts
(`LimitHold.until/1` lifts ended holds), and runs `attempt` again. The
turn itself is the sign-in check: no extra `claude auth status` call, so
no second token refresh path (see the open question). A turn that is
signed in on any account ends the wait.

### D2. A ceiling parks with an ask

The wait is bounded by `sign_in_wait` (config, default 7200 seconds),
counted from the first `:signed_out` of this turn. Past it `turn/3`
returns the existing `{:error, text}`, and the runner, for this one
error, parks the task run with an ask naming each account's login
command (`Accounts` already builds `login` per account), records
`harness_fault`, and opens a `question` inbox item for the person. The
loop is not `failed`: it is `:waiting`, as for any ask, and resumes when
answered. `sign_in_wait: 0` keeps today's behaviour.

The ceiling and the default are an assumption until measured; the
incident gives one point (a loss that cleared within about 20 minutes).

### D3. The message names the real command

`Cli.not_signed_in/0` text becomes "agent CLI not signed in on this
account; run claude /login" and does not tell a loop account to export
`CLAUDE_CODE_OAUTH_TOKEN`. `Accounts` compares the returned error to
this text, so the constant stays the single source.

### D4. The watch restarts a loop ended only by a harness fault

`ended/3` reads the newest loop's last event. When the loop's outcome is
`failed`, its last task run carries `ask` starting "harness fault:", and
no hold of the loop's accounts stands (`LimitHold.until/1` is `nil` for
each), `decide/2` treats the change as not ended and starts it, at most
`harness_restarts` times (config, default 2) per change. The count is the
number of earlier loops of the change whose last event is that fault.
Every other failed or stalled loop stays in `waiting` as today. The
reason text for the held case says "its loop X ended failed on a harness
fault; the watch starts it again when the hold lifts at T".

### D5. Why not retry inside the runner

A harness fault is also raised for a missing executable and for an agent
exit. Retrying all of them inside the runner would hide real faults. The
sign-in loss is the one fault with a known cure by waiting and a
check (the next turn) that tells it apart.

## Open Questions

### Q1. Why did the CLI lose its sign-in after the converge?

Not decided; no guess. Evidence in the code, each a candidate and none
shown to be the cause:

1. `probe-loop.sh` runs `claude auth status --json` once per Claude
   account (the `agent` case), as the loop account, with
   `CLAUDE_CONFIG_DIR` set for a dir account and unset for the default
   one. Its header says it "changes nothing"; that holds for the files
   the script reads, but the CLI itself may refresh an OAuth token when
   it reads status. If refresh tokens rotate, a refresh in the probe
   while a loop's `claude` process holds the old token could invalidate
   one of them (concurrent token refresh). Unverified.
2. The converge task "The checkout's own marketplace and the plugins its
   settings enable, installed as the account"
   (`roles/loop_host/tasks/repo.yml`, `files/loop_plugins.py`) runs
   `claude plugin marketplace add` and plugin installs under each
   account's `CLAUDE_CONFIG_DIR` (or `~/.claude`). These commands write
   under the configuration directory, which is also where
   `.credentials.json` lives (`roles/loop_host/tasks/account.yml` stats
   that file). The role never touches the credentials file by name, but
   the CLI writes its own state files in the same directory.
3. `Agent.Stream.not_signed_in?/1` also answers true for any event with
   `"error": "authentication_failed"`. A transient 401 from the API, or a
   failed refresh on a network blip, is read as a sign-in loss and then
   held as `signed_out` on every account at once, which matches "both
   accounts at the same minute" as well as a real sign-out would.

Evidence from the host, reported by the coordinator on 2026-11-13
(file times there are MSK, UTC+3; converted here):

- `/home/dev1/.claude/.credentials.json` mtime 06:26:42Z and
  `/home/dev2/.claude/.credentials.json` mtime 06:26:47Z: both refreshed
  3h18m before the converge (09:44Z) and not touched since. Neither the
  converge nor the 09:55Z turns rewrote credentials. dev1's `expiresAt`
  is about 4 hours ahead at the time of the report, so it had not expired.
- `plugins/known_marketplaces.json`: dev2 at 09:42:57Z (inside the
  converge), dev1 at 10:28Z (a later probe). `installed_plugins.json` and
  `settings.json` date from 2026-11-08. The converge rewrote the
  marketplace list under each account's config directory and nothing else
  there.
- At 10:15Z to 10:20Z one-turn `claude -p` probes passed on both accounts,
  with and without `CLAUDE_CONFIG_DIR`.

Reading: candidate 1 (a refresh racing a turn) is unlikely, because the
credentials file did not change. Candidates 2 and 3 remain. Candidate 2
is narrowed to the marketplace write, since only
`known_marketplaces.json` changed; whether a rewritten marketplace list
can make a running CLI report a lost sign-in is not shown. Candidate 3 is
not tested by this evidence.

Still to collect (task 3.1, not a guess): the raw `authentication_failed`
events of the loop turns at 09:55Z. They say whether the CLI reported a
failed authentication (candidate 3) or "Not logged in" (a missing or
unreadable credentials file).

## Risks

- A long wait holds a lane slot's loop idle; the notice and the ceiling
  make that visible. The slot itself is released, since the wait is
  outside the turn's `after` clause.
- D4 can restart a loop that faults on every start. The restart count
  bounds it and a restart past the count stays in `waiting`.
