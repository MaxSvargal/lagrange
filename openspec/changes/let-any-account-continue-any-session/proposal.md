## Why

The owner ordered on 2026-11-29 (translated): it must not matter which Claude account takes the work; any account can continue any unfinished work of another harness. Today the work of a turn is split by account. The loop worktree, its `_build`, the claims, the slots and the holds already belong to the loop: the runner writes them, they are group-writable for the loop group, and no claim names an account. The session is the exception. The agent CLI keeps a session in its account's `projects/<cwd slug>/<id>.jsonl`, and a resume pins the turn to the account holding that file (`lagrange@110643c55:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:204`) or, for a pool user, to a marker under the account's slots directory (`lagrange@110643c55:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:216`). A session whose account is held, limited or signed out waits for that account while the other accounts idle, and the approved proposal of `spread-turns-over-one-loops-accounts` states it as a rule: "A resumed session stays on the account that holds it".

On 130 the CLI writes every transcript `0600` (1209 of 1209 files in `~dev2/.claude/projects`), the project directories of loop turns `0700`, and `/home/dev2` is `0750`, so `dev1` can neither open a `dev2` session nor find it: `claude --resume` looks only in its own `projects` and answers "No conversation found". See design.md, Evidence.

## What Changes

- **A session belongs to the loop (`coding-loop/FR-1910`).** A resumed turn takes its account by the rule a new turn uses: the unheld account with the fewest running turns below its `turns`. A turn a limit refused continues the same session on whichever account takes it. The resume pin, its file lookup and the `sessions/` markers are deleted (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:143`, `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:184`).
- **A turn opens its session to the loop group (`coding-loop/FR-1911`).** Before and after each turn, as the turn's own uid, the CLI wrapper opens the cwd's project directory to the group when the account's `projects` is the host's session store link (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:99`).
- **One session store per host (`deployment/FR-1672`).** The `loop_host` role makes `<loop root>/sessions` (the owner's, group the loop group, setgid, `2770`) and links every pool account's `projects` path to it, copying the sessions already there and keeping the old directory beside it (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:55`).

## Drafts superseded or folded in

- Folds in `keep-a-user-account-signed-in-as-its-user` (`coding-loop/FR-1895`, the pool re-read at each turn) by merging its branch; this change relies on it and adds nothing to it.
- Folds in `resume-a-session-the-usage-limit-stopped` for slot turns: its `coding-loop/FR-1885/S3` resumes a refused turn on its session, and this change drops the "only on its own account" condition its branch added. Its lane resume pass (`Lagrange.Loop.Sessions.pass/1`) keeps its recorded account; a lane worktree under a home another account cannot enter is a host matter (design.md, Host changes).
- Supersedes none of `hold-a-loop-through-a-sign-in-loss`, `close-the-sign-in-leftovers`, `lapse-claims-without-a-heartbeat`, `resume-a-loop-a-watch-restart-orphaned`, `keep-claims-and-runs-in-step-with-main` and `measure-busy-turns-against-each-accounts-capacity`: claims already lapse by heartbeat and holder, never by account, and a sign-in loss now holds a turn only when every account is out, which `hold-a-loop-through-a-sign-in-loss` still covers.
- Supersedes the resume sentence of `coding-loop/FR-240` ("A turn that resumes a session SHALL run on the account whose directory holds that session, and wait for that account"), its scenario `coding-loop/FR-240/S3` and the last clause of `coding-loop/FR-240/S10`, in the approved change `spread-turns-over-one-loops-accounts`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1910`, `coding-loop/FR-1911` (added); they replace the resume rule of `coding-loop/FR-240`.
- `deployment`: `deployment/FR-1672` (added); it extends `deployment/FR-264`.

## Non-Goals

- Running every turn as one uid. The `dev2` row runs as `dev2` to keep its own sign-in (`spread-turns-over-one-loops-accounts`, design D8); a second sign-in is ruled out.
- Lane worktrees outside the loop root. A lane in `~dev2/orch` is not enterable by `dev1`; the remedy is a host placement, named in design.md.

## Metric

- Resumed turns that wait for a held account while another account of the pool is free: every such resume on 2026-11-29 (the pin). Target 0.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`, `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`; tests `accounts_test.exs`, `session_store_test.exs`.
- `lagrange_host`: role `loop_host` (`tasks/sessions.yml` new, `tasks/account.yml`, `files/lagrange-session-store` new, `defaults/main.yml`); test `loop_host_session_store_test.exs`.
