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
- Cross-uid probe with per-slug links (2026-11-29, revised design): cwd `~dev1/loops/_loop/probe-lgacctany/work` and store `.../store/<slug>` (`2770 dev1:resher`), `projects/<slug>` of each account a link to it. `dev2` started session `7c0c827d-d57a-41db-b09e-6ad885bb8e95` (reply "one"), transcript opened to `0660 dev2:resher`. `dev1` resumed it: its CLI found the session through its own link, returned the same session id and appended to the `dev2`-owned transcript (216933 to 244123 bytes, still `0660 dev2:resher`), but answered the weekly limit (exit 1, API 429, resets 2026-12-03). The model's "two" is the one step the probe could not show.

## Decisions

### D1. One store, linked per loop cwd

The CLI has no setting for where it keeps sessions apart from the whole configuration directory, which also holds the sign-in, and `claude --resume` looks only in its own `projects/<cwd slug>`. A link of that one slug directory to a store directory both uids reach is the smallest change that makes the resume find a loop session on any account. It is made per turn, by the turn's own uid, and only for cwds under the profile root (slots and loop worktrees). Moving or linking an account's whole `projects` would move the open transcripts of sessions running now (the operator's lanes run as `dev2` all day), and their later resumes would read a stale copy; per slug, nothing outside the loop's cwds changes. The store is the owner's, group the loop group, setgid, `2770`, under the profile root (`~/loops/_loop/sessions`), beside the slots and claims that already belong to the loop; the role makes only that directory.

A real `projects/<slug>` left by turns from before this change is moved into the store once, entry by entry, never over an entry the store holds, and then replaced by the link. This runs only before a turn, when the run that holds the slot starts its only turn in that cwd, so no turn of that slot writes there. A directory it cannot empty (an entry the store already holds, such as another account's `memory`) is left as it is and named in one warning; that account's sessions in it then stay its own.

### D2. Each turn opens its own session

The CLI creates transcripts `0600` and project directories `0700` regardless of the umask, and a default ACL cannot help, since an explicit `0600` create masks the named group out. So before and after each loop turn, as the turn's uid (the owner for its rows, `sudo -n lagrange-as USER` for a user row), the wrapper gives the group read and write on the entries of `<store>/<slug>` it owns. Making the store directory before the turn means the CLI finds it group-writable. A uid can only open its own files, so the after step is what hands a session to the other uid; a turn killed before it leaves its newest files closed until its uid's next turn in that cwd.

### D3. A resume is a turn like any other

With D1 and D2 every account reads every loop session, so the resume pin has no purpose: the resumed turn takes the account a new turn would take, through the same single pick (`Accounts.pick/1`), with no condition of its own; lane `lgloadonly-1129` replaces the `turns` comparison at that one call site. The pin's file lookup and the `sessions/` markers it needed for user rows are deleted. A turn a limit refused continues its session on the next account (`coding-loop/FR-1885/S3` without its own-account condition). The pool is re-read at each turn (`coding-loop/FR-1895`, merged from `keep-a-user-account-signed-in-as-its-user`).

### D4. Claims, slots, holds and worktrees stay

They are the loop's already: the runner writes them, they name the change or the account's capacity, never the account that did the work, and they lapse by heartbeat or holder.

## Host changes (for the orchestrator, role `loop_host`; not applied here)

1. Converge the `loop_host` role with this change on the dev server host. With the live declaration (`lagrange_loop_owner: {name: dev1}`, `lagrange_loop_group: resher`, two pool rows) it makes `/home/dev1/loops/_loop/sessions` (`dev1:resher 2770`) and nothing else. No new key. No account's home changes at converge; each loop turn adds its own slug link.
2. Order: the store must exist before the loop runs this code, else a turn's `mkdir -p` makes it with the owner's umask and no setgid; converge first.

## Risks / Trade-offs

- [A session killed before its after step stays closed to the other uid] → its own uid opens it on its next turn in that cwd; until then a resume on the other uid fails with a CLI error, as an unknown session does today.
- [A slot's sessions from before this change stay in the account that made them when the move is left] → named in one warning; new sessions go to the store.
- [Every account sees every transcript] → the pool accounts are agent accounts of one owner in one group; the store is `2770`, closed to others.
- [Two accounts resume one session at once] → a run owns its worktree and has one turn at a time; the claim keeps a lane and the loop off one change.

## Reuse record (Principle XI)

Searched `accounts.ex`, `agent/cli.ex`, `sessions.ex`, `limit_hold.ex`, `claims.ex` and the `loop_host` role for session, resume, projects and shared-tree code. Reused: the pool's pick (`take/4`), the `lagrange-as` path of `Agent.Cli`, the role's account rows (`lagrange_acct_claude`). Rejected: linking each account's whole `projects` (moves the transcripts of sessions running now); one uid for every turn (needs a second sign-in, ruled out by design D8 of `spread-turns-over-one-loops-accounts`); copying a transcript into the taking account's `projects` (same mode problem, plus a copy per turn); default ACLs (masked by the CLI's explicit modes).
