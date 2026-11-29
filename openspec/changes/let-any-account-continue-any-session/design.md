## Context

See proposal.md, Why. The pool of `spread-turns-over-one-loops-accounts` runs turns of the owner's rows as the owner and turns of a `user` row as that user. Everything a turn leaves behind is the loop's and group-writable except the agent CLI's session, which lives in the account's own `projects` directory with owner-only modes.

## Evidence

Read on 130 on 2026-11-29 as `dev2` and through `sudo -n -u dev1`:

- Profile `~dev1/.config/lagrange/loop_host.exs`: `accounts: [[name: "dev1", turns: 10], [name: "dev2", user: "dev2", turns: 20]]`. The loop group is `resher` (gid 1000); `dev1` and `dev2` are members.
- `~dev2/.claude/projects`: 1209 `*.jsonl`, all mode 600; 304 project directories mode 700 (for example `-home-dev1-loops--loop-slots-lagrange-8671cc63-1`). The turn runs with umask 002, so the CLI sets these modes itself.
- `/home/dev2` is `drwxr-x--- dev2:dev2` with no ACL; `/home/dev1` carries `group:resher:--x`. `~dev1/loops` and `~dev1/loops/_loop/*` are `drwxrwsr-x dev1:resher`; slot 1's `_build/dev`, `_build/test` and `_build/as-dev2` hold no entry without `g+w`.
- `~dev1/loops/_loop/accounts/dev2/sessions` holds 729 resume markers.
- 19 `refs/claims/*` on `/srv/git/lagrange.git`; a claim blob names branch, host, path, pid and time, never an account.
- Probe in `~dev2/orch/lgacctany-1129-probe`: `dev2` ran `claude -p "reply with the word one"`, session `f73e58e4-aa7f-4f19-beba-aadece7832d9`, transcript `-rw------- dev2:dev2`. As `dev1`: `cd` refused, resume exit 1. With the project directory moved into a store (`2770 dev2:resher`) and opened (`chmod -R g+rwX`), `dev1` opens the transcript (`test -r` yes) but its CLI answers "No conversation found" because its own `projects` does not link to the store. `dev2` resumed through the link: reply "two", the same session id, the transcript appended in place and still `0660 dev2:resher`.

## Decisions

### D1. One store, linked as every account's `projects`

The CLI has no setting for where it keeps sessions apart from the whole configuration directory, which also holds the sign-in. A link of `projects` to one directory is the smallest change that makes `claude --resume ID` find any session on any account, for the loop's turns and for a person's or lane's session alike. The store is the owner's, group the loop group, setgid, `2770`, under the first checkout's loop root (`~/loops/_loop/sessions`), beside the slots and claims that already belong to the loop. The role makes the links, as the account that owns each path, and copies what a `projects` directory already holds (no file is overwritten) before keeping it as `projects.before-store`, so no session is lost and a second converge changes nothing.

### D2. Each turn opens its own session

The CLI creates transcripts `0600` and project directories `0700` regardless of the umask, and a default ACL cannot help, since an explicit `0600` create masks the named group out. So the loop opens them: before and after each turn, as the turn's uid (the owner for its rows, `sudo -n lagrange-as USER` for a user row), `mkdir -p` the cwd's project directory and `chmod -R g+rwX` it with setgid. The step runs only when the account's `projects` is a link, so a laptop with a plain `~/.claude` keeps its owner-only modes. Making the directory before the turn means the CLI finds it group-writable and never makes it `0700`. A uid can only open its own files, so the after step is what hands a session to the other uid; a turn whose process was killed before it leaves its newest files closed until its uid's next turn in that worktree.

### D3. A resume is a turn like any other

With D1 and D2 every account reads every session, so the resume pin has no purpose: the resumed turn takes the account a new turn would take. The pin's file lookup and the `sessions/` markers it needed for user rows are deleted. A turn a limit refused continues its session on the next account (`coding-loop/FR-1885/S3` without its own-account condition). The pool is re-read at each turn (`coding-loop/FR-1895`, merged from `keep-a-user-account-signed-in-as-its-user`).

### D4. Claims, slots, holds and worktrees stay

They are the loop's already: the runner writes them, they name the change or the account's capacity, never the account that did the work, and they lapse by heartbeat or holder.

## Host changes (for the orchestrator, role `loop_host`; not applied here)

1. Converge the `loop_host` role with this change on the dev server host. With the live declaration (`lagrange_loop_owner: {name: dev1}`, `lagrange_loop_claude_accounts: [{name: dev1, turns: 10}, {user: dev2, as_user: true, turns: 20}]`, `lagrange_loop_group: resher`) the new tasks make `/home/dev1/loops/_loop/sessions` (`dev1:resher 2770`), link `/home/dev1/.claude/projects` and `/home/dev2/.claude/projects` to it and keep the old directories as `projects.before-store`. No new key is needed; `lagrange_loop_session_store_helper` defaults to `/usr/local/bin/lagrange-session-store`.
2. Converge when no interactive `dev2` or `dev1` session runs, or accept that such a session keeps writing its open transcript under `projects.before-store` until it ends.
3. Converge the role before the loop runs this code: on a host without the links a resume on another account starts empty ("No conversation found").
4. For lanes outside the loop: run them in a worktree under the shared loop root (for example `~dev1/loops/_loop/worktrees/NAME` or another `resher` setgid directory), since `/home/dev2` is closed to `dev1`. With the store linked, `claude --resume ID` then works from either account.

## Risks / Trade-offs

- [A session killed before its after step stays closed to the other uid] → its own uid opens it on its next turn in that worktree; the next resume on the other uid fails with "No conversation found" and the turn ends with that fault, as an unknown session does today.
- [Every account sees every transcript] → the pool accounts are agent accounts of one owner in one group; the store is `2770`, closed to others.
- [Two accounts resume one session at once] → a run owns its worktree and has one turn at a time; the claim keeps a lane and the loop off one change.

## Reuse record (Principle XI)

Searched `accounts.ex`, `agent/cli.ex`, `sessions.ex`, `limit_hold.ex`, `claims.ex` and the `loop_host` role for session, resume, projects and shared-tree code. Reused: the pool's pick (`take/4`), the `lagrange-as` path of `Agent.Cli`, the role's account rows (`lagrange_acct_claude`). Rejected: one uid for every turn (needs a second sign-in, ruled out by design D8 of `spread-turns-over-one-loops-accounts`); copying a transcript into the taking account's `projects` (same mode problem, plus a copy per turn); default ACLs (masked by the CLI's explicit modes).
