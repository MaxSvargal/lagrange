## ADDED Requirements

### Requirement: `deployment/FR-1672` - one session store for every account of the pool

When the pool `lagrange_loop_claude_accounts` names more than one account and the host has a checkout, the `loop_host` role SHALL make the session store `<loop root of the first checkout>/sessions`, owned by the loop owner, group `lagrange_loop_group`, mode 2770, and SHALL link every pool account's `projects` path to it: `~/.claude/projects` of the owner's default sign-in, `<dir>/projects` of a row with a `dir`, and `~USER/.claude/projects` of a row whose turns run as `USER`, each made as the account that owns the path, the owner's rows first. A `projects` directory already there SHALL have its entries copied into the store without overwriting a file, opened to the group, and SHALL be kept as `projects.before-store`. A link already in place SHALL change nothing.

#### Scenario: an account's sessions move into the store once {#deployment/FR-1672/S1}
- **GIVEN** an account whose `projects` holds a project directory 0700 with a transcript 0600, and an empty store
- **WHEN** the role's helper links the account, and runs again
- **THEN** `projects` links to the store, the transcript is in the store open to the group, the old directory is kept as `projects.before-store`, and the second run prints nothing and exits 0; the role's tasks make the store 2770 with the loop group and link every pool account
