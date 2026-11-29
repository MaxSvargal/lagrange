## Why

On 2026-11-28 the loop_host role moved the pool row `dev2` of the host profile on 130 from a sign-in directory under the owner's home (`/home/dev1/.config/lagrange/claude/dev2`) to the default sign-in of the Unix user `dev2` (`user: "dev2"`, dir `~dev2/.claude`). The user `dev2` is signed in. Lagrange loop runs started after the change took 44 `lagrange-as dev2` turns in three hours. RESHER loop runs took none, and the orchestrator inbox kept a hold `not signed in on /home/dev1/.config/lagrange/claude/dev2`.

The cause is code. A run reads the host profile once at its start (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:164`) and keeps that pool for its whole life. The RESHER runs taking turns had started before the change (`lagrange-loop-44e51be2` at 2026-11-28 15:31Z). They still ran `dev2` as the owner with the old directory, which holds no sign-in. Each try answered not signed in and placed a 30-minute hold (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:165`): 127 holds in all, the latest at 2026-11-29 05:24Z. The turn then fell to `dev1`, which is quota-held until 2026-12-03. Nothing drops a hold on a directory the pool no longer names, so status shows it to every loop. A user account's sign-in was never checked either: before this change the clause at `packages/lagrange_loop/lib/lagrange/loop/preflight.ex:118` answered unknown. See design.md, Evidence.

## What Changes

- **A run's pool follows the profile file (`coding-loop/FR-1895`).** `Lagrange.Loop.Accounts.pool/2` reads the rows from the profile file each time it loads (`HostProfile.current_accounts/1`, `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:103`).
- **Stale holds and states are dropped (`coding-loop/FR-1892`).** When a turn loads a profile pool, and when a run starts, the loop lifts the `limit:` holds and deletes the kept sign-in states of directories no row names, and logs each one once (`packages/lagrange_loop/lib/lagrange/loop/account_state.ex:114`).
- **A user account is checked as its user (`coding-loop/FR-1893`).** The check runs `sudo -n lagrange-as USER` with `claude auth status`, the path the turn takes, and reads only the exit status (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:160`).
- **Only a sign-in answer signs a user account out (`coding-loop/FR-1894`).** A refused sudo, a CLI that is not found, or an exit with no result places no sign-in hold on a user account (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:108`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1892`, `coding-loop/FR-1893`, `coding-loop/FR-1894`, `coding-loop/FR-1895` (added). They refine `coding-loop/FR-240`, `coding-loop/FR-471` and `coding-loop/FR-1657`.

## Non-Goals

- Host state. The role still has to remove the old directory, restart the runs that predate this code, and bump the RESHER pin. These are listed in design.md, Host changes, and the orchestrator applies them through the role.
- Re-copying a partial `_build/as-USER` in a slot. No slot on 130 holds a broken copy, and the RESHER slots hold none at all, because no `dev2` turn ever ran there.

## Metric

- Holds on a directory no profile row names, still standing an hour after the row changed: 1 standing (127 placed) on 2026-11-29. Target 0, gone at the first turn after the change.
- RESHER turns on `dev2` in the three hours after a profile change: 0. Target: the same share as the Lagrange runs.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`, `account_state.ex`, `host_profile.ex`, `preflight.ex`, `runner.ex`, `agent/cli.ex`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`.
