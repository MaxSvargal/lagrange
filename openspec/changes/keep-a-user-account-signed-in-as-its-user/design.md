## Context

The loop host's pool of agent CLI accounts is the `accounts` entry of the host profile (`coding-loop/FR-240`). The loop_host role writes it from `lagrange_loop_claude_accounts` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2`). A row naming another Unix user with `as_user: true` gets no directory and runs as that user. Any other row gets `~/.config/lagrange/claude/NAME` under the owner's home (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:28`). A turn on a user row runs `sudo -n /usr/local/bin/lagrange-as USER sh -c ...` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:239`), allowed by `/etc/sudoers.d/lagrange-loop-pool` (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml:61`).

## Evidence

All read on 130 on 2026-11-29, as dev1 through `lagrange-as -n dev1`, with read-only transactions on `lagrange_loop_dev1`. This is host state, outside this repository.

- `/home/dev1/.config/lagrange/loop_host.exs` (mtime 2026-11-28 21:43 +0300) holds `[name: "dev1", turns: 10], [name: "dev2", user: "dev2", turns: 10]`.
- The holds table has 127 rows with target `limit:/home/dev1/.config/lagrange/claude/dev2` and reason `not signed in on /home/dev1/.config/lagrange/claude/dev2`, placed by `loop`. They come roughly every 30 minutes (the `limit_wait`) up to 2026-11-29 05:24:14Z, and the newest still stands until 05:54Z. There is one row for `limit:~dev2/.claude` (2026-11-28 19:08Z, from a run on the new profile). The settings table has no `account.state:` key at all.
- `events` with `repo_root=/home/dev1/loops/resher`: every RESHER `loop_started` names `sign_in: [{dir: /home/dev1/.config/lagrange/claude/dev2, status: signed out}]`, the last at 2026-11-28 16:36Z. Every Lagrange `loop_started` after the change names `{dir: ~dev2/.claude, status: unknown}` (04:06Z, 03:23Z, 02:45Z).
- `turn_waiting` events of RESHER loop `44e51be2` carry `limit_until` equal to those holds' ends (04:37:09Z, 05:24:09Z, 05:54:14Z). Its unit `lagrange-loop-44e51be2.service` has been active since 2026-11-28 18:31:58 +0300, before the profile changed. The other RESHER runs that took turns in the window, `8c6f3cf9` (2026-11-16) and `57fdf830` (2026-11-28 15:35Z), also started before it. The RESHER runs started at 2026-11-29 05:42Z had taken no turn yet when this was read.
- `/home/dev1/.config/lagrange/claude/dev2/.claude.json` has mtime 2026-11-29 08:24 +0300 (05:24Z), the minute of the newest hold. The old run still starts the CLI there as dev1, and the directory holds no `.credentials.json`.
- No RESHER slot under `/home/dev1/loops/_loop/slots/resher-95382337/` holds a `_build/as-dev2`. Lagrange slots 1 to 5 and 7 to 12 do. The RESHER slots are `dev1:resher` mode 2775, their `_build` files are all group-writable, and dev2 is in group `resher`. So permissions are not the cause.
- `sudo -n -l /usr/local/bin/lagrange-as dev2 sh -c true` as dev1 exits 0. `sudo -n lagrange-as dev2 sh -c 'claude auth status --json ...'` exits 0 for dev2. On this CLI, `claude auth status --json` exits 0 signed in and 1 for an empty config dir (exit status only, output discarded).
- RESHER pins Lagrange `c03a645e9` (`/home/dev1/loops/resher/mix.lock`). Its `accounts.ex`, `agent/cli.ex` and `runner.ex` are the same as main's in this respect: the profile is read once in `profile/2` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:164`), and a not-signed-in answer places the hold (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:165`).
- No hold or state file names the old directory under `/home/dev1/loops/_loop` (`accounts`, `kept`, `turns`, `proofs`, `patches`) or in the loops' `state-reported.json`. Only the event logs `.git/gatehouse/events.jsonl` do. The holds are rows in the loop database, so this lane removed no file.

## Decisions

- **D1. Re-read the profile's rows at each pool load (FR-1895).** The run keeps its `HostProfile` for every other key. Only `accounts` is read again, through the same validation as at start. A file that stops reading keeps the start rows, so a half-written converge cannot empty the pool. Restarting runs on a converge would cost every running turn. Reading a small file once per turn costs nothing.
- **D2. Drop stale holds and states where the pool loads (FR-1892).** This happens in `Accounts.turn/3` and at the run's start (`runner.ex` `sign_in/2`), only for a profile pool (every row has slots). A default-account pool belongs to a loop with no profile accounts and must not lift holds another reader set. Each lifted hold and deleted state is logged once. After that it is gone, so later loads log nothing.
- **D3. Check a user account as that user, by exit status (FR-1893).** The check uses the turn's own `sudo -n lagrange-as USER` path, so a sudoers or PATH fault shows up in the check as well as in the turn. Reading only the exit status keeps the account's details out of the loop's logs. The inner script maps the CLI's 0 and 1 to 0 and 3, so a sudo refusal (exit 1) is unknown, not signed out.
- **D4. A user account is signed out only on a sign-in answer (FR-1894).** `Accounts.signed_out_answer?/2` is the one rule, used by the start's holds. The turn path already holds an account only on `Cli.not_signed_in/0`, the CLI's own answer.

## Host changes (for the orchestrator, role `loop_host`; not applied here)

1. Restart `lagrange-loop-44e51be2.service` on 130 as dev1, and any other run unit active since before 2026-11-28 18:43Z. These are host actions, not role text. They run code without D1 and keep placing the stale hold until they end.
2. Bump the RESHER Lagrange pin (`/home/dev1/loops/resher/mix.lock`, now `c03a645e9`) to a main that carries this change, so later profile changes reach running RESHER runs without a restart.
3. In `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml`, after "Each Claude account's directory, created as the owner when absent", add a task that removes each directory under `{{ lagrange_acct_home }}/.config/lagrange/claude/` that no `lagrange_acct_claude` row names as `dir`. Today the old `/home/dev1/.config/lagrange/claude/dev2` stays, and an old run keeps writing `.claude.json` into it. Run this task only after step 1.
4. No sudoers, file-mode or profile-key change is needed. `/etc/sudoers.d/lagrange-loop-pool` already lets dev1 run `lagrange-as dev2 *`, and the profile row is right.

## Risks / Trade-offs

- [A converge writes the profile while a turn reads it] -> a file that does not evaluate keeps the start rows (D1). A half-written but valid file is not possible with the role's atomic template write.
- [Two runs drop the same stale hold at once] -> both lift it and both log. The log is once per process that found the hold standing, which is at most the number of runs active at that moment.
