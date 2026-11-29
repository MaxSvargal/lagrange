## ADDED Requirements

### Requirement: `deployment/FR-1672` - one session store for every account of the pool

When the pool `lagrange_loop_claude_accounts` names more than one account and the host has a checkout, the `loop_host` role SHALL make the session store `<loop root of the first checkout>/sessions`, owned by the loop owner, group `lagrange_loop_group`, set-group-ID, mode 2770. The role SHALL NOT move, copy or link any account's `projects` directory; each turn links its own project directory into the store (`coding-loop/FR-1911`).

#### Scenario: the role makes the store and leaves the homes alone {#deployment/FR-1672/S1}
- **GIVEN** the `loop_host` role
- **WHEN** its session store task is read
- **THEN** it makes `<loop root>/sessions` owned by the owner, group the loop group, mode 2770, it names no `projects` path and no link, and the account tasks include it only for a pool of more than one account
