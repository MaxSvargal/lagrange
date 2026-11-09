## Context

See proposal.md, Why. Today each row of `lagrange_loop_accounts` is a Unix account with its own clones under `~/loops`, host profile, loop database `lagrange_loop_<name>`, rootless `dockerd`, subordinate ids, prepush seats under `~/prepush`, `lagrange-green` units and loop units switched by the row's `watch`. The live dev server has `dev1` (runs `lagrange-loop-lagrange.service`, the prepush seats and the green prover) and `dev2`. The loop names an account by its agent CLI configuration directory (`Lagrange.Loop.LimitHold.account/0`), and the machine turn limit counts slot files under the profile's `root` (`Lagrange.Loop.TurnSlots`), so both already work across every loop that shares one profile. All loops of one Unix account share its host profile and therefore its database and its `root`.

## Goals / Non-Goals

**Goals:** one loop and one checkout per product on a host; every product's loop on the host uses every signed-in Claude account at once; a limit on one account stops only that account; one green prover, one engine, one pass store per host; a migration the converge applies to the live server without losing data; several orchestrators share one product loop without dispatching a change twice.

**Non-Goals:** running a turn under another uid; moving or reading any sign-in; sharing the pass store between seats (`deployment/FR-263`, its own change); a scheduler that weighs accounts by remaining quota.

## Decisions

### D1. The loop owner is `dev1`

The owner is the Unix account that already runs the live loop, holds `~/loops/lagrange`, the database `lagrange_loop_dev1`, the prepush seats and the green prover. Choosing it moves no data. The declaration names it in a new variable, `lagrange_loop_owner`, one mapping with `name` and optionally the budget keys; `lagrange_loop_accounts` is gone, so the live declaration migrates once, in this change. The owner works in every `lagrange_loop_repos` row, so `repos:` has no place on it, and `watch:` moves to the repository row, where it says whether that product's loop runs. Everything that looped over the rows (group, lingering, subids, engine, bwrap read-back, database role, profile, clones, seats, green units) now runs once. `LagrangeHost.LoopRows` refuses the old variable and the obsolete keys before any command, naming where each belongs; the role asserts the owner too, for plays that skip the Mix task. A refusal here costs the operator one edit and loses nothing, while a guess (first row of the old list wins) would leave a second loop running on the same product.

Alternative rejected: keep `lagrange_loop_accounts` with one row. It reads as a list of loop accounts, which is the model this change removes, and renaming later would make the live declaration migrate twice.

### D2. A Claude account is a configuration directory the owner holds

Each `lagrange_loop_claude_accounts` row names a directory, `dir` or `~/.config/lagrange/claude/<name>`, created 0700 and owned by the owner, with one exception: the row named after the owner with no `dir` is the owner's own default sign-in. Its turns run with `CLAUDE_CONFIG_DIR` unset, so the CLI reads `~/.claude` and `~/.claude.json` exactly as an interactive session of the owner does; pointing `CLAUDE_CONFIG_DIR` at `~/.claude` instead would make the CLI look for its settings file inside that directory and miss `~/.claude.json`, which holds the default sign-in's account state. No other row may name `~/.claude`. A person signs a new account in once, as the owner: `CLAUDE_CONFIG_DIR=<dir> claude /login`. The converge never opens a file inside, and tells "signed in" apart only by the presence of `.credentials.json` (a stat, no read). `dev2`'s own `~/.claude` is never read or moved: the account is signed in again under the owner.

Alternative rejected: run each turn as the account's Unix user through the run-as helper (`deployment/FR-076`). Every turn would write the owner's worktree as another uid, so the checkout, `_build`, `deps` and the git objects would need group-writable modes or ACLs; each account would need its own bwrap/AppArmor grant, its own engine socket or access to the owner's, and a sudo rule from the owner to each account. The directory choice keeps one uid, one grant, one socket and no sudo.

The owner reopened this on 2026-11-09 for sign-ins that already exist: D8 lets a row name another Unix user's default sign-in, and pays the costs above for that row only.

### D3. Turns take an account from a host-wide pool

The converge writes the pool into the owner's profile as `accounts: [[name:, dir:, turns:]]` (`coding-loop/FR-140`), so every product loop of the owner reads the same pool, the same `root` and the same database. `Lagrange.Loop.Accounts` wraps every agent turn:

- the candidates are the session's account for a resumed session (the directory holding `projects/*/<session>.jsonl`), else the whole pool;
- it takes, in one step, the machine slot (`TurnSlots`, the `lanes` limit) and an account slot under `<root>/accounts/<name>/`, choosing among unheld accounts below their `turns` the one with the fewest live slot files, the first on a tie; if either slot is missing it releases what it took, waits 250 ms and tries again, so a turn waiting for an account never sits on a machine slot;
- the turn runs with `CLAUDE_CONFIG_DIR=<dir>` (unset for the default sign-in of D2, whose hold and session key is `~/.claude`), and with `CLAUDE_CODE_OAUTH_TOKEN` and `ANTHROPIC_API_KEY` unset, because a token in the service's environment file (`coding-loop/FR-141`) would otherwise override the directory;
- the account slot is chosen under a short lock, the file `<root>/accounts/.pick`, taken like a slot. A slot or lock file that is empty or names no owner (a process killed between creating and writing it) is free once it is older than one second, and a lock older than ten seconds is taken over with a warning, since a choice takes milliseconds; a turn therefore never waits on a file nobody will remove;
- an account the CLI refuses as not signed in is held for `limit_wait` and the turn moves on. When every account the turn may use is held for that reason, the turn ends at once as not signed in with one notice naming the accounts and the sign-in command, instead of waiting out holds that a sign-in, not time, lifts, and instead of a notice saying the turns move elsewhere when there is nowhere to move;
- the turn result carries the account's `dir`, so `LimitHold.guard/3` holds the refused account, not the process's default one, and the retry goes back through the pool: a new session moves to another account at once, a resumed one waits for its own (`coding-loop/FR-013/S1`).

With no `accounts`, the pool is the single default account (`LimitHold.account/0`) with no env change, which is today's behaviour. Holds already live in the loop database without a repository, so every product loop sees them.

Alternatives rejected: round-robin (ignores turn length and holds); a per-account `lanes` in the watch (the watch starts loops, not turns; the turn is the unit that consumes an account).

### D4. Resumed sessions stay on their account

A Claude session lives in its account's directory, so a resume elsewhere starts empty. The pin is found by a file lookup, not stored, so it survives a loop restart and a parked run answered days later. A session found in no directory (deleted, or the pool changed) runs on any account, as a resume does today.

### D5. One green prover, no lock

Only the owner gets `lagrange-green.path` and `.service`. A oneshot unit never runs twice at once, and `PathChanged` on an active unit starts nothing, so `lagrange-green` runs serially. The mirror's `lagrange-green.lock` existed to serialize provers of different accounts and is removed. The skip on "the failed marker names this sha" stays: it was introduced against a second account proving a sha the first had failed, but with proofs that coalesce to the newest main it is what stops the service from proving a failed main again on every request until main moves; a person retries by removing the marker. The skip on "green covers this sha" stays too: a late request for an older main is still useless. The busy-seat retry stays, since lanes and people use the same seats. How a proof treats a main that moves during it is `coalesce-green-proofs-to-the-newest-main`'s: no proof is cancelled, and after each one the newest main is proved next. This change removes only the lock, and its `deployment/FR-262` text is that change's with the lock gone and the owner as the one prover. `update-ref refs/heads/green NEW OLD` keeps a hand-run `lagrange-green` from moving green backwards.

### D6. One engine and one pass store per host

The engine, subids and the bwrap read-back loop over the single owner row, so one rootless `dockerd` serves every product and seat. The pass store of `Gatehouse.Tests.Store` is one directory per product repository per host, `<mirror_root>/<repo>.passes`, which every prepush seat clone links to (`deployment/FR-263`). With one owner the seats are the owner's alone, so each store has one writer. This change does not touch the store.

### D7. Several orchestrators share one product loop

The product loop is the only dispatcher of its approved changes. The rest reuses what the loop already has:

| Concern | Mechanism |
| --- | --- |
| Commands from many chats, local or remote | the loop database decides one at a time per run (`coding-loop/FR-014`), through `mix lagrange.loop` on the host or its MCP server (`coding-loop/FR-009`) |
| An operator's request | a draft change, an approval or a priority on the base (`coding-loop/FR-015`, `FR-017`, `FR-055`); a product's request to the platform as an intake branch |
| Two changes touching one shape | contract locks (`coding-loop/FR-016`) |
| One writer per branch | each run has its worktree and branch; the base moves only through the lander queue (`coding-loop/FR-155`) and a non-force push to the mirror |
| A lane outside the loop | a claim on the shared remote, below |

The new piece is the change claim. It reuses `Gatehouse.OpenSpec.IdClaims`: the same remote (`id_remote:`, `server` on every clone the converge makes), the same push without force that rejects a second claimant, and the same claimant blob (branch, host, path, time, nonce), under a second prefix `refs/claims/`. The watch lists the claims once per tick; a change claimed and not live in this loop waits, named with its holder, whether its next step is a code run or a plan run. The watch claims before it launches either, and deletes its claim once the change has no running loop of either kind. A remote that does not answer is treated as no claims, so a broken network never stops the loop (the user rule). A lane takes and drops a claim with `mix lagrange.loop claim|release CHANGE`, or takes it when it is created with `mix gatehouse.lane.new NAME --change CHANGE`; there a remote that does not answer is a refusal with a non-zero exit, `no claim taken: remote did not answer`, because the person asked for a claim and must not believe they hold one. A claim names a branch, so a detached `HEAD` is refused.

A claim can outlive its holder: a lane deleted without releasing, a loop checkout removed. The blob says where the holder lives, so a claim older than one hour whose holder is on this host and whose checkout (and, for a lane, branch) is gone, or, for a loop, whose watch process (its pid is in the blob) no longer runs, counts as no claim; a claimant replaces it with a push `--force-with-lease` on the ref's old value, so two claimants racing for a stale claim still leave one winner, and a refused replacement is reported as the holder's claim once, never retried in a loop. A retired account's checkout stays on purpose, so the watch process, not the directory, says whether a loop holder is gone. A holder on another host cannot be checked from here and is never presumed gone; `mix lagrange.loop release --force CHANGE` drops any claim and names whom it dropped.

### D8. Another Unix user's default sign-in joins the pool

The server pool is signed in already, as `dev1` and `dev2`, each in its own `~/.claude`; a second `/login` and any copy of a credential file are ruled out. A row `{user: dev2}` with no `dir` is therefore `dev2`'s default sign-in, and its turns run as `dev2`:

- `Lagrange.Loop.Agent.Cli` runs `sudo -n /usr/local/bin/lagrange-as dev2 sh -c 'cd CHECKOUT && umask 002 && DOCKER_HOST=<dev2's socket> exec env -u CLAUDE_CONFIG_DIR K=V... claude ARGS'`, the prompt still redirected by the owner's shell, so `dev2` reads no file of the owner's to get it. `sudo` resets the environment, so the turn's variables are passed by name; none holds a credential. A checkout `dev2` cannot enter fails the turn instead of running in `dev2`'s home. Git refuses a repository another uid owns, so the turn's process tree alone trusts every repository through `safe.directory=*` in git's command scope (`GIT_CONFIG_COUNT`); nothing in `dev2`'s home or `/etc/gitconfig` changes for it.
- The converge writes `/etc/sudoers.d/lagrange-loop-pool`, `dev1 ALL=(root) NOPASSWD: /usr/local/bin/lagrange-as dev2 *`, validated by `visudo`, and adds `dev2` to `loopers`. `lagrange-as` drops to `dev2` before the command runs, so the rule gives `dev1` exactly `dev2`'s rights.
- The owner's checkouts and the loop root beside them (`~/loops` by default) are shared with `loopers`: group, `g+rwX`, set-group-ID directories and `core.sharedRepository=group`, applied as the owner to the files the owner owns; the owner's home gets `g:loopers:--x` through an ACL (`acl` is in the base role), and nothing else of the home changes. Loop units run with `UMask=0002` and the turn with `umask 002`, so both uids keep writing each other's files.
- Holds key on `~dev2/.claude`. The owner cannot list `dev2`'s 0700 directory, so D4's file lookup is replaced for this row by a marker, `<root>/accounts/dev2/sessions/<id>`, written after each turn on it.
- `dev2`'s turns use `dev2`'s own rootless engine; `/run/user/<dev1>` is closed to it. So retiring `dev2` as a loop owner (`deployment/FR-265`) keeps its `docker.service` when a row names it as `user`, and stops only its loop and green units. Its sign-in, group and home stay as for any retired account.
- `mix host.probe --loop` asks `claude auth status` as `dev2` in a second probe, since the owner's probe cannot see `dev2`'s sign-in.

### Reuse record (Principle XI)

Candidates searched with `git grep` for lease, claim, placement, slot, hold and account:

- `Lagrange.Loop.TurnSlots` (machine slot files): reused for the account slots; gains try-take and free so two slots are taken together.
- `Lagrange.Loop.LimitHold` and `Store.Hold` (holds keyed by config directory): reused unchanged as the per-account hold; `guard/3` reads the refused account from the turn.
- `Lagrange.Loop.HostProfile` (validated keys): gains `accounts`.
- `Gatehouse.OpenSpec.IdClaims` (refs on the shared remote): reused for change claims with a prefix argument.
- `Lagrange.Loop.Locks` (contract locks), `Store.Hold` targets, `PriorityHold`: considered for claims and rejected, because they live in one host's database and a lane elsewhere cannot see them.
- `deployment/FR-076` run-as helper: considered for running turns and rejected (D2).
- `loop_plugins.py`: reused per account directory through `CLAUDE_CONFIG_DIR`.

## Risks / Trade-offs

- [One owner is a single failure domain: a broken home or engine stops every product loop] → the same was true of `dev1` today for the only live loop; `mix host.probe --loop` names it.
- [A token in `~/.config/lagrange/loop.env` would silently pin every turn to one account] → the pool unsets it per turn; with no pool it is kept.
- [Two loops on one account exceed its quota faster] → `turns` caps it, and a refusal holds only that account.
- [A claim left by a crashed lane blocks a change] → `status` names the holder; a gone holder on the same host lapses after an hour, and `mix lagrange.loop release --force` drops any other; the loop releases only its own.
- [Retiring a former account could cut a proof or a turn in half, and the owner's prover has no lock against it] → the retire runs before the owner's checkouts and green units, stops new starts first, waits for the running proof, prepush runs and turns, and fails the converge rather than stop them.
- [A pool `user` writes the owner's checkouts, and the owner gains that user's rights through the sudo rule] → the rule names `lagrange-as USER` alone, the shared tree is `~/loops`, and the home only gains traverse for `loopers`; the pool users are agent accounts the owner already drives.
- [Plugins differ per account directory] → the converge installs them per directory from each checkout.

## Migration Plan

1. The orchestrator rewrites the host repository's declaration: `lagrange_loop_owner: {name: dev1, ...budgets}` in place of `lagrange_loop_accounts`; `watch: true` and `prepush: true` on the `lagrange` repository row; `lagrange_loop_claude_accounts: [{name: dev1}, {name: dev2}]`, where `dev1` with no `dir` is the owner's default sign-in; `lagrange_loop_retired: [dev2]`.
2. The converge (task `retire.yml`, `deployment/FR-265`), before it writes the owner's checkouts and green units, disables `dev2`'s `lagrange-green.path`, `lagrange-loop-*.service` and `docker.service` and stops the path unit, pauses each active loop unit's checkout with `mix lagrange.loop pause` as `dev2`, waits up to `lagrange_loop_retire_wait` for `dev2`'s running proof, prepush units, live loops and agent turns to end, then stops exactly the units it found; reading their state first makes a second converge change nothing, and a wait that runs out fails the converge with nothing stopped. Only accounts listed in `lagrange_loop_retired` are touched, never another member of the group. It names `dev2`'s `~/loops` and `~/prepush` as unused and deletes nothing. `dev2` stays in `loopers`, its database `lagrange_loop_dev2` stays, its login stays.
3. The converge creates `/home/dev1/.config/lagrange/claude/dev2` and prints `CLAUDE_CONFIG_DIR=/home/dev1/.config/lagrange/claude/dev2 claude /login`; the owner signs `dev2`'s subscription in there once. Until then the pool holds `dev2` after its first refusal and keeps running on `dev1`.
4. With the server pool already signed in, the declaration names `{name: dev1}` and `{user: dev2}` in `lagrange_loop_claude_accounts` instead of step 3's directory, and `dev2` stays in `lagrange_loop_retired`; the converge writes the sudoers rule, shares `~dev1/loops` with `loopers` and keeps `dev2`'s engine. No `/login` runs.
5. The post-receive hook is rewritten by the owner only; `lagrange-green.lock` in the mirror is left as an unused file.

Rollback: restore the two-row declaration (the previous `loop_host` role) and converge; `dev2`'s units come back from its untouched files.

## Open Questions

None. Settled on 2026-11-09: a pool row may name another Unix user's default sign-in (D8). Settled on 2026-11-08: the rename to `lagrange_loop_owner` lands in this change; the pool does not weigh accounts by remaining quota until a week of per-account usage is measured; `mix gatehouse.lane.new --change C` takes the claim; the probe reads sign-in once per account directory.

## Enforcement

- `deployment/FR-264/S2`, `deployment/FR-247/S2`: `packages/lagrange_host/test/host_declaration_test.exs` (`LoopRows` refusals).
- `deployment/FR-264/S1`, `deployment/FR-265/S1`: `packages/lagrange_host/test/loop_host_checkouts_test.exs` (real role tasks over stubs); `deployment/FR-264/S1` also in molecule `loop_host`.
- `deployment/FR-262/S7` and the lock removal: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real `lagrange-green` over a real bare mirror.
- `coding-loop/FR-240`, `coding-loop/FR-013/S6`: `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs` and `subscription_limit_test.exs`.
- `coding-loop/FR-140/S5`: `packages/lagrange_loop/test/host_profile_test.exs`.
- `coding-loop/FR-241`: `packages/lagrange_loop/test/lagrange/loop/claims_test.exs` over a real bare remote; S7 in `packages/gatehouse_openspec/test/lane_new_test.exs`.
- `deployment/FR-265/S2` to `S5`, `deployment/FR-264/S3`: `packages/lagrange_host/test/loop_host_checkouts_test.exs`; `deployment/FR-264/S4`: `host_declaration_test.exs`; `deployment/FR-251/S6`: `host_probe_loop_test.exs`.
- `coding-loop/FR-240/S10`: `accounts_test.exs` through the real `Agent.Cli` with a stub `lagrange-as`; `coding-loop/FR-240/S11`: `service_unit_test.exs`; `coding-loop/FR-140/S6`: `host_profile_test.exs`.
- `deployment/FR-251`: `packages/lagrange_host/test/host_probe_loop_test.exs`.
