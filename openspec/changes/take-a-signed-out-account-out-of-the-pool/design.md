## Context

`Accounts.attempt/4` runs a turn on the first free account. A result of
`Cli.not_signed_in()` on an account with its own slots places
`LimitHold.place(dir, now + limit_wait, "not signed in on DIR", "loop")`
and tries the next account; `LimitHold.until/1` lifts the hold once its
time passes, so the account is tried again every `limit_wait`.

## Evidence

MEASURED 2026-11-25 about 09:00 UTC on 130.17.17.61, read only (loop
database through `lagrange-as -n dev1 psql` with `BEGIN READ ONLY`; files
through `sudo -n -u dev1 ls`), lane loopaudit-1125, report
`~/orch/loopaudit-1125.md`, catalogue row C8:

- `holds` with target `limit:/home/dev1/.config/lagrange/claude/dev2` and
  reason `not signed in on ...`: 50 from 2026-11-23 22:37 to 2026-11-25
  08:19 UTC, 2022 min held in all, each lifted by `loop` after 30 to 109 min.
- `items` kind `notice` about it: 26, all addressed to the orchestrator,
  all open.
- `/home/dev1/.config/lagrange/claude/dev2/` holds `.claude.json`,
  `settings.json`, `projects`, `sessions` and no `.credentials.json`.
- Loop 2a3a63ca's `loop_started` event (2026-11-25 05:18 UTC) holds
  `sign_in: [{"dir": "/home/dev1/.config/lagrange/claude/dev2", "status": "signed out", "account": "dev2"}]`.
- Lane t26fix-1125 found the same account signed out on 2026-11-25.
- Other token and session stalls of the week, for scale: 2
  `rate_limit` holds on `/home/dev1/.claude` of 190 min each (11-24 17:58
  UTC); 4 `none_signed_in` holds on 11-20 22:19 to 23:14 UTC; 12
  `harness_fault` "agent CLI not found: claude is not an executable on
  PATH" (11-19 to 11-24).

## Decisions

### D1 Two strikes, then a file watch

One `not signed in` can be a token refresh race; two with no sign-in
between are a missing sign-in. The account then comes back when its
credentials file's mtime changes, which is what `claude /login` does.

### D2 The person, once

Only a person can sign in, so the item is the person's, keyed by the
account, and the per-turn notices stop.

## Risks / Trade-offs

- A pool of one signed-out account leaves no account; the existing
  `none_signed_in` path holds the run as today.
