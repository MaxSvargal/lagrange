## Context

The loop host runs one loop owner (`dev1`) and spreads turns over the Claude accounts of `lagrange_loop_claude_accounts`. A row naming another Unix `user` made that account's turns run as the user (`deployment/FR-264`, design D8), sharing the owner's worktrees through the loop group. Mix writes `_build` and `deps` as whoever runs it, and later touches them with an explicit time, which only the owner may do. Read before choosing: `tasks/account.yml`, `group.yml`, `accounts_exist.yml`, `steward.yml`, `checkouts.yml` (pool sudoers), the `toolchain` role's `lagrange-as`, `Lagrange.Loop.Accounts` and `Lagrange.Loop.Agent.Cli`.

## Decisions

### D1. Turns run as the worktree's owner with the account's sign-in dir (FR-1520)

Options: (a) run the agent CLI as the owner with a sign-in dir per account; (b) keep running as the other uid and give its mix writes a build path of its own (`MIX_BUILD_ROOT`, FR-514 (d)); (c) `sudo` per mix command back to the owner.

Chosen: (a). The role already supports a sign-in dir per row (`dir`, default `~/.config/lagrange/claude/<name>` under the owner's home) and `Lagrange.Loop.Accounts` already runs such a row as the owner with `CLAUDE_CONFIG_DIR`; no runner code changes. It covers every writer at once: the CLI, its tool calls, compiles, `deps.get` and gates, where (b) covers `_build` only (`deps` stays shared, and a second build root costs a full compile per account) and (c) needs a sudo rule per command and misses any tool the agent starts. Cost: the account signs in once more, under the owner's home; the converge already prints the command for a dir with no sign-in, and the pool runs on the other accounts until then. Sessions held under `~dev2/.claude` are not resumed under the new dir; a resume falls back to a fresh pick, as for any session no account holds.

A row may still say `as_user: true`. Then (b) applies, through FR-514 (d), which this change leaves to its draft. `lagrange_loop_pool_users` keeps its meaning (every other user a row names), so the retire task, group, docker, browser, scratch and the pool sudoers do not change for `dev2`.

### D2. The loop operator acts through `lagrange-as` and one wrapper (FR-1521)

The account is named by `lagrange_loop_operator` and off by default, so no other host gets it. Its sudoers file is rendered from `lagrange_loop_operator_targets` (owner, every row's `user` and `name`, pool users), filtered to names `getent` knows, with `visudo -cf` as the guard, mirroring `steward.yml`. Only two command shapes: `lagrange-as [-n] ACCOUNT *` and `lagrange-loopops *`; no `ALL`, no `-e` (the caller's environment), no `-s`. The wrapper takes its settings from a root-owned file and ignores the override under sudo, like `lagrange-serve`.

What it does not loosen: the person-only commands are refused by the wrapper as they are for the orchestrator, and the gates read `GATEHOUSE_ACTOR` as before. What it does hold: `lagrange-as dev1 *` is the reach of the loop owner's account, which the owner asked for (act as the owner, read every account's worktrees and logs). An agent with that shell can set any actor variable, as the owner can today; the guard against person-only actions for that path stays the orchestrator skill's escalation list. FR-547's socket delegate is the narrower path for the loop verbs and can replace the wrapper when it lands.

No production key, no deploy rights, no product secrets: the role makes no key pair, writes only public keys from the inventory, refuses a private key, and grants nothing on any host other than this one.

### D3. The repair runs on every converge and is a no-op once clean (FR-1522)

A one-time task that is also idempotent is simplest as a guarded command on each converge: `find ! -uid OWNER -execdir chown -h OWNER`, reporting `changed` only on its `changed:` lines. `-execdir` and `-h` keep a path another account controls from redirecting root's `chown` through a swapped directory or a link; `-xdev` keeps it on the loop root's filesystem. The same helper backs `lagrange-loopops repair`, so the operator can repair between converges without a broader rule.

## Risks

- A turn of a row with `as_user: true` still running during a converge loses ownership of files it made; with FR-1520 no such row exists on 130.17.17.61.
- Role tests that run plays (`:local_play`) are refused on a converged host (`deployment/FR-304`), so the tests here read the role's YAML and run its scripts directly; the rendered vars and sudoers were checked once by a read-only render and `visudo -cf` on 130.17.17.61.
