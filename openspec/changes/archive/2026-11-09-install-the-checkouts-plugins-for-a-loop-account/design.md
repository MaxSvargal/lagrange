## Context

`Lagrange.Loop.Skills` finds a skill under `.claude/skills/`, or in a plugin the settings
enable, through the project's directory marketplace, the account's installed plugin list or
a known marketplace under `CLAUDE_CONFIG_DIR`. The checkout's settings name a GitHub
marketplace, which an offline account cannot fetch, so only the installed list can serve.

## Decisions

### D1. The checkout is the marketplace

`files/loop_plugins.py` is sent on stdin to `python3 -I -` as the account through
`lagrange-as -n`, with the checkout path and the account's home. It runs from the home, so no
project settings apply. It reads the marketplace name from
`.claude-plugin/marketplace.json` and the enabled keys `plugin@name` from `.claude/settings.json`,
and exits silently when either file names nothing. Python is already on every managed host
because Ansible needs it, and the JSON is read, not matched by text.

### D2. Idempotence reads the account's own files

`~/.claude/plugins/known_marketplaces.json` (or `CLAUDE_CONFIG_DIR`) holds the marketplace's
source path; `installed_plugins.json` holds the installed keys.

- Known at the checkout's real path: no `marketplace add`.
- Not known, or known at another path: `claude plugin marketplace add CHECKOUT`, which points
  the marketplace at the checkout.
- An enabled plugin not installed: `claude plugin install KEY`.
- An enabled plugin installed while the marketplace had to be re-pointed, or whose recorded
  `gitCommitSha` differs from the checkout's `HEAD`: `claude plugin update KEY`. A local
  experiment showed `update` refreshes the cached copy by that sha when the version is unchanged.

Each command that ran prints `changed: ...`, and the task reports changed only then. Under
check mode the task is skipped, as the fetch of the fast-forward is.

### D3. A failure is a warning

Per the user rule, a failed command prints `warning: ...` with the last line of its error
and the play goes on; the probe fails the account until the skill resolves. Rejected: failing
the converge (it would stop every other account).

### D4. The probe reads the same files

The `skill` row is `ok` when `.claude/skills/lagrange-lane-protocol/SKILL.md` exists in the
clone, or when an enabled key of the checkout's settings has an `installPath` in
`installed_plugins.json` holding `skills/lagrange-lane-protocol/SKILL.md`; otherwise `fail`.
The probe parses the JSON with `python3 -I`, so compact and pretty files read alike. No mix task prints the preflight's skill check, and a new one would be code nobody asked for,
so the probe reads the files. It skips a repository whose clone is missing, which the `clone`
row names.

## Enforcement

- `deployment/FR-255/S1` to `S3`: `test/loop_host_checkouts_test.exs`, the real role over a
  real bare mirror and clones, with a stub `claude`.
- `deployment/FR-255/S4`: `test/host_probe_loop_test.exs`, over the stubbed remote.
