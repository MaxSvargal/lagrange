## Why

The owner asked on 2026-11-05: "The local loop must work exactly like
the remote one, right?" The drafts mean it to: the loop runs "on the
machine that holds the checkout, the developer's or a server"
(`run-a-change-through-a-coding-loop`), with one database per machine
(`coding-loop/FR-008`). Nothing states what may differ between the two
machines, and nothing checks that they behave alike. Three things would
let them drift without anyone seeing it:

- Any setting a host could override in its environment. A staging host
  with another `repairs` or another reviewer model lands changes a
  developer's machine would have sent back.
- A service manager that starts something other than the command a
  person runs. The staging host keeps the loop alive as an OS service;
  a unit that adds flags or a wrapper script is a second code path.
- Know-how assembled into prompts in Lagrange code. A host on an older
  Lagrange runs older instructions than the person's chat reads, and
  nobody can evaluate them apart from a run.

## What Changes

- **One loop, one runner, one code path** (`coding-loop/FR-140`). A
  host profile, a file outside the repository named by
  `LAGRANGE_LOOP_HOST`, holds the only values that may differ between
  hosts: the host's name, its paths, its database, its service manager
  and the machine's budgets (lanes, plan, weekly tokens, reserve). The
  loop refuses a profile with any other key. Behaviour stays in the
  product's `loop:` settings on the base. `status` names the profile
  and each value it supplies.
- **The service runs the command a person runs** (`coding-loop/FR-141`).
  `mix lagrange.loop setup` writes a unit for the profile's service
  manager (`launchd`, `systemd` or `none`) whose command is exactly
  `mix lagrange.loop watch` in the checkout. On `none`, a person runs
  `watch --detach` (`coding-loop/FR-008`).
- **A parity check** (`coding-loop/FR-142`). One recorded scenario runs
  twice, once under a local profile and once under a staging-like
  profile with a temporary-directory service stub, and the two runs
  must leave identical records once the host fields are normalised.
  The host fields are a closed list; normalising anything else fails
  the check.
- **Thin role prompts** (`coding-loop/FR-143`). The runner sends each
  role only its role, the skill to invoke, the change and tasks, the
  budget, the stop and escalation rules, the tool list and the data the
  role cannot fetch with its tools (the handoff, the reviewer's diff).
  All know-how lives in versioned skills.
- **Each role runs a named skill, wherever it comes from**
  (`coding-loop/FR-144`). Planner and coder keep the product's
  `openspec-propose`, `openspec-update-change` and
  `openspec-apply-change`; the reviewer runs `lagrange-reviewer` unless
  `loop: [skills: [review:]]` names another; every session follows
  `lagrange-lane-protocol`. A skill an enabled plugin provides counts as
  present, not only one under `.claude/skills/`, which needs SCR-001 on
  `coding-loop/FR-002`. Each session's run event names every skill it
  was given with its source and content hash.

## Non-Goals

- One product's loop on two hosts at once, or syncing bases between
  hosts. The operator runs the loop on one host; moving it is a stop,
  a push by a person, and a start on the other.
- Running a loop role on another agent CLI. The loop runs
  `:delegated_cli` only (`coding-loop/FR-007`); the skills serve Cursor
  and other tools in people's and lanes' sessions, not as loop roles.
- New deploy tooling. The staging host is reached over SSH as
  `deploy-a-stable-base-to-staging` reaches it.
- The skills' text. `give-each-loop-role-a-versioned-skill` writes them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-140` to `coding-loop/FR-144`.

## Impact

- `packages/lagrange_loop` (app `lagrange_loop`): the host profile
  reader and its closed key list, `status`'s profile block,
  `setup`'s service unit writer for `launchd`, `systemd` and `none`,
  the role prompt builder with its field list, skill resolution across
  the worktree and enabled plugins, the skill run event; the parity
  scenario, its stub agent CLI and service stub under `test/support/`.
- The runner's task commit calls the shared task commit of
  `give-each-loop-role-a-versioned-skill`, so a lane and the runner
  write one commit shape.
- SCR-001 on `run-a-change-through-a-coding-loop` (`coding-loop/FR-002`).

## Consumers

- RESHER: the owner runs the loop on a laptop and moves it to the
  staging host as a service. Cost: one host profile per machine.
  Escape hatch: no profile gives the defaults (paths beside the
  checkout, no service, the `loop:` settings' budgets).
- Lagrange's own orchestrator sessions, which switch from lane mode to
  the local loop with no change in what a reviewer reads.

## Evidence

- The owner's question of 2026-11-05, quoted under Why.
- `coding-loop/FR-008` (one machine per run) and the
  `run-a-change-through-a-coding-loop` proposal (the developer's machine
  or a server).
- The 2026-11-05 lanes, where a `PreToolUse` hook keyed on a session's
  working directory ran another repository's precommit: behaviour that
  depended on where a session ran, not on its settings.
