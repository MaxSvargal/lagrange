## Context

See proposal.md, Why. Today each row of `lagrange_loop_accounts` is a Unix account with its own clones under `~/loops`, host profile, loop database `lagrange_loop_<name>`, rootless `dockerd`, subordinate ids, prepush seats under `~/prepush`, `lagrange-green` units and loop units switched by the row's `watch`. The live dev server has `dev1` (runs `lagrange-loop-lagrange.service`, the prepush seats and the green prover) and `dev2`. The loop names an account by its agent CLI configuration directory (`Lagrange.Loop.LimitHold.account/0`), and the machine turn limit counts slot files under the profile's `root` (`Lagrange.Loop.TurnSlots`), so both already work across every loop that shares one profile. All loops of one Unix account share its host profile and therefore its database and its `root`.

## Goals / Non-Goals

**Goals:** one loop and one checkout per product on a host; every product's loop on the host uses every signed-in Claude account at once; a limit on one account stops only that account; one green prover, one engine, one pass store per host; a migration the converge applies to the live server without losing data; several orchestrators share one product loop without dispatching a change twice.

**Non-Goals:** running a turn under another uid; moving or reading any sign-in; sharing the pass store between seats (`deployment/FR-263`, its own change); a scheduler that weighs accounts by remaining quota.

## Decisions

### D1. The loop owner is `dev1`

The owner is the Unix account that already runs the live loop, holds `~/loops/lagrange`, the database `lagrange_loop_dev1`, the prepush seats and the green prover. Choosing it moves no data. `lagrange_loop_accounts` keeps its name and holds exactly one row; the owner works in every `lagrange_loop_repos` row, so `repos:` leaves the row, and `watch:` moves to the repository row, where it says whether that product's loop runs. Everything that looped over the rows (group, lingering, subids, engine, bwrap read-back, database role, profile, clones, seats, green units) now runs once. `LagrangeHost.LoopRows` refuses a second row and the obsolete keys before any command, naming where each belongs; the role asserts the single row too, for plays that skip the Mix task. A refusal here costs the operator one edit and loses nothing, while a guess (first row wins) would leave a second loop running on the same product.

Alternative: a new variable `lagrange_loop_owner: dev1`. Clearer, but it renames a variable read by five modules, the molecule scenarios and the live declaration in one step; kept as an open question.

### D2. A Claude account is a configuration directory the owner holds

Each `lagrange_loop_claude_accounts` row names a directory, `dir` or `~/.config/lagrange/claude/<name>`, created 0700 and owned by the owner; `dev1`'s row sets `dir: ~/.claude` to keep its current sign-in. A person signs a new account in once, as the owner: `CLAUDE_CONFIG_DIR=<dir> claude /login`. The converge never opens a file inside, and tells "signed in" apart only by the presence of `.credentials.json` (a stat, no read). `dev2`'s own `~/.claude` is never read or moved: the account is signed in again under the owner.

Alternative rejected: run each turn as the account's Unix user through the run-as helper (`deployment/FR-076`). Every turn would write the owner's worktree as another uid, so the checkout, `_build`, `deps` and the git objects would need group-writable modes or ACLs; each account would need its own bwrap/AppArmor grant, its own engine socket or access to the owner's, and a sudo rule from the owner to each account. The directory choice keeps one uid, one grant, one socket and no sudo.

### D3. Turns take an account from a host-wide pool

The converge writes the pool into the owner's profile as `accounts: [[name:, dir:, turns:]]` (`coding-loop/FR-140`), so every product loop of the owner reads the same pool, the same `root` and the same database. `Lagrange.Loop.Accounts` wraps every agent turn:

- the candidates are the session's account for a resumed session (the directory holding `projects/*/<session>.jsonl`), else the whole pool;
- it takes, in one step, the machine slot (`TurnSlots`, the `lanes` limit) and an account slot under `<root>/accounts/<name>/`, choosing among unheld accounts below their `turns` the one with the fewest live slot files, the first on a tie; if either slot is missing it releases what it took, waits 250 ms and tries again, so a turn waiting for an account never sits on a machine slot;
- the turn runs with `CLAUDE_CONFIG_DIR=<dir>`, and with `CLAUDE_CODE_OAUTH_TOKEN` and `ANTHROPIC_API_KEY` unset, because a token in the service's environment file (`coding-loop/FR-141`) would otherwise override the directory;
- the turn result carries the account's `dir`, so `LimitHold.guard/3` holds the refused account, not the process's default one, and the retry goes back through the pool: a new session moves to another account at once, a resumed one waits for its own (`coding-loop/FR-013/S1`).

With no `accounts`, the pool is the single default account (`LimitHold.account/0`) with no env change, which is today's behaviour. Holds already live in the loop database without a repository, so every product loop sees them.

Alternatives rejected: round-robin (ignores turn length and holds); a per-account `lanes` in the watch (the watch starts loops, not turns; the turn is the unit that consumes an account).

### D4. Resumed sessions stay on their account

A Claude session lives in its account's directory, so a resume elsewhere starts empty. The pin is found by a file lookup, not stored, so it survives a loop restart and a parked run answered days later. A session found in no directory (deleted, or the pool changed) runs on any account, as a resume does today.

### D5. One green prover, no lock, no cross-account skip

Only the owner gets `lagrange-green.path` and `.service`. A oneshot unit never runs twice at once, and `PathChanged` on an active unit starts nothing, so `lagrange-green` runs serially. The mirror's `lagrange-green.lock` existed to serialize provers of different accounts and is removed. The skip on "the failed marker names this sha" existed so a second account would not prove again what the first failed; with one prover the service exits when the request equals the sha it last proved, and a person who asks again (rewrites the request) gets a new proof. The skip on "green covers this sha" stays: a late request for an older main is still useless. The busy-seat retry stays, since lanes and people use the same seats. How a proof treats a main that moves during it (today the supersede cancel) is left to `lane/green-coalesce`; this change touches only the lock and the failed-marker skip, and the `deployment/FR-262` text here takes that lane's wording on rebase. `update-ref refs/heads/green NEW OLD` keeps a hand-run `lagrange-green` from moving green backwards.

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

The new piece is the change claim. It reuses `Gatehouse.OpenSpec.IdClaims`: the same remote (`id_remote:`, `server` on every clone the converge makes), the same push without force that rejects a second claimant, and the same claimant blob (branch, host, path, time, nonce), under a second prefix `refs/claims/`. The watch lists the claims once per tick; a change claimed and not live in this loop waits, named with its holder. The watch claims before it launches and records its own claims under `<root>/claims/`, and deletes a claim (ref and record) once its change has no live loop. A remote that does not answer is treated as no claims, so a broken network never stops the loop (the user rule). A lane takes and drops a claim with `mix lagrange.loop claim|release CHANGE`.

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
- [A claim left by a crashed lane blocks a change] → `status` names the holder and `mix lagrange.loop release` drops it; the loop releases only its own.
- [Plugins differ per account directory] → the converge installs them per directory from each checkout.

## Migration Plan

1. The orchestrator rewrites the host repository's declaration: `lagrange_loop_accounts: [{name: dev1, ...budgets}]`; `watch: true` and `prepush: true` on the `lagrange` repository row; `lagrange_loop_claude_accounts: [{name: dev1, dir: ~/.claude}, {name: dev2}]`.
2. The converge (task `retire.yml`, `deployment/FR-265`) stops and disables `dev2`'s `lagrange-loop-*.service`, `lagrange-green.path`, `lagrange-green.service` and `docker.service`, as `dev2`, reading their state first so a second converge changes nothing; it names `dev2`'s `~/loops` and `~/prepush` as unused and deletes nothing. `dev2` stays in `loopers`, its database `lagrange_loop_dev2` stays, its login stays.
3. The converge creates `/home/dev1/.config/lagrange/claude/dev2` and prints `CLAUDE_CONFIG_DIR=/home/dev1/.config/lagrange/claude/dev2 claude /login`; the owner signs `dev2`'s subscription in there once. Until then the pool holds `dev2` after its first refusal and keeps running on `dev1`.
4. The post-receive hook is rewritten by the owner only; `lagrange-green.lock` in the mirror is left as an unused file.

Rollback: restore the two-row declaration (the previous `loop_host` role) and converge; `dev2`'s units come back from its untouched files.

## Open Questions

- Rename `lagrange_loop_accounts` to `lagrange_loop_owner` (a string)? Recommended: yes, in a follow-up change once this one is live, with the old name refused naming the new one.
- Should the pool weigh accounts by remaining weekly quota instead of running turns? Recommended: no until one week of per-account usage is measured; `turns` covers the known case.
- Should `mix gatehouse.lane.new` take the claim itself? Recommended: yes, as `--change C`, in the lane-protocol skill's next revision; the loop command is enough to start.

## Enforcement

- `deployment/FR-264/S2`, `deployment/FR-247/S2`: `packages/lagrange_host/test/host_declaration_test.exs` (`LoopRows` refusals).
- `deployment/FR-264/S1`, `deployment/FR-265/S1`: `packages/lagrange_host/test/loop_host_checkouts_test.exs` (real role tasks over stubs); `deployment/FR-264/S1` also in molecule `loop_host`.
- `deployment/FR-262/S7` and the lock removal: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real `lagrange-green` over a real bare mirror.
- `coding-loop/FR-240`, `coding-loop/FR-013/S6`: `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs` and `subscription_limit_test.exs`.
- `coding-loop/FR-140/S5`: `packages/lagrange_loop/test/host_profile_test.exs`.
- `coding-loop/FR-241`: `packages/lagrange_loop/test/lagrange/loop/claims_test.exs` over a real bare remote.
