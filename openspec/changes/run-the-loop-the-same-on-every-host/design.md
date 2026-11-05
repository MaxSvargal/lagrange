## Context

The loop drafts build one runner in `packages/lagrange_loop`: the
watch, the runs, the gates, the landing, the inbox and the MCP server.
Nothing in them names a host; the roles table of
`drive-a-loop-from-a-chat-within-limits` names who decides, not where.
Two hosts are planned: the developer's machine, where the orchestrator
today emulates the loop in lane mode (`coding-loop/FR-127`), and the
staging host, where the loop runs unattended as an OS service and
deploys staging by rule (`coding-loop/FR-045`). The owner's answer to
"the local loop must work exactly like the remote one" is yes: one
loop, configured per host, never different in behaviour.

## Goals / Non-Goals

**Goals:** one code path on every host; a closed list of what a host
may set; a check that two hosts leave the same records; prompts that
carry no know-how.

**Non-Goals:** see the proposal.

## Decisions

### D1. A host profile with a closed key list

The profile is a file of Elixir terms, read as `.gatehouse.exs` is
read, at the path `LAGRANGE_LOOP_HOST` names (default
`$XDG_CONFIG_HOME/lagrange/loop_host.exs`; absent means every default).
Its keys, all optional:

| Key | Default | Why a host may differ |
|---|---|---|
| `name` | the machine's hostname | labels records and `status` |
| `root` | `<checkout>/../_loop` | worktrees, scratch worktrees, logs |
| `database` | the local socket of `setup` | one database per machine (`coding-loop/FR-008`) |
| `service` | `none` | `launchd`, `systemd` or `none` (D2) |
| `lanes` | the `loop:` value | the machine's limit (`coding-loop/FR-012`) |
| `plan`, `weekly_tokens`, `reserve` | the `loop:` values | the subscription signed in on that machine (`coding-loop/FR-060` onward) |

Any other key refuses the start and names the key and the file, so a
host cannot change `repairs`, `models`, `gate`, `skills`, `staging` or
any other behaviour. `status` prints the profile's path and each value
it supplied beside the `loop:` value it replaced. Credentials stay in
the service manager's environment or the person's shell, never in the
profile or the repository.

Alternatives: per-host overrides of `.gatehouse.exs` (rejected: any
behaviour key could drift, and the base would not say what ran);
environment variables per key (rejected: an open list, invisible in
`status`).

### D2. The service runs `mix lagrange.loop watch`, nothing else

`setup` writes, for `launchd`, a user agent plist under
`~/Library/LaunchAgents/`, and for `systemd`, a user unit under
`~/.config/systemd/user/`; for `none` it writes nothing. Each unit's
command is `mix lagrange.loop watch` with the checkout as its working
directory, and its environment holds only `MIX_ENV`, `PATH` and
`LAGRANGE_LOOP_HOST`; the agent CLI's token comes from an environment
file the operator writes on the host. Restart on failure. `setup`
prints the unit it wrote and the command to enable it; enabling is the
operator's act over SSH. Alternatives: a release (rejected:
`lagrange_loop` is `only: [:dev, :test]` and never part of a release);
a wrapper script (rejected: a second code path a person never runs).

### D3. The parity check is a recorded scenario under two profiles

A fixture product with one approved change of two tasks runs end to
end under the stub agent CLI, which replays recorded `stream-json`
sessions, and a stub `mix host.deploy`. It runs twice: profile `local`
(`service: none`) and profile `staging` (`service: systemd`, whose
service manager is a stub that records the unit and runs its command
in a temporary directory). The comparator reads each run's records and
normalises only the host fields:

- absolute paths under the profile's `root` and the checkout;
- the profile's `name` and the service unit's name;
- timestamps, durations, process ids, database ids;
- git author and committer identity and dates;
- the `driver` field (`loop` or `lane`, `coding-loop/FR-145`).

Records compared: every run event in order (kind, task, outcome,
actor, model, skill names and hashes, findings), every commit on the
run's branch and on the base (subject, body, trailers, tree hash), the
verdict record's entries (`testing/FR-1034`), the review note on each
landed merge (`coding-loop/FR-043`), the inbox items with their
addressees (`coding-loop/FR-054`), `status --json` and the staging tag.
Budgets are set so neither profile's budget binds; a binding budget is
`coding-loop/FR-064`'s scenario and runs the same code. A record the
comparator does not know, or a field normalised outside the list,
fails the check, so a new record joins the check when it is added.

Alternatives: compare final state only (rejected: misses an order or
addressee difference); run on the real staging host (rejected: needs
SSH and minutes, and D1 makes the profile the only input that differs;
the real host's run is `coding-loop/FR-045`'s smoke).

### D4. Thin prompts: fields, not instructions

The prompt builder takes one struct per session and renders, in this
order: the skill invocation line, `role`, `change`, `tasks`, `budget`
(`session_tokens`, the soft share point, turns), the stop rules, the
escalation rule, the tool list, the line "Follow
`lagrange-lane-protocol`.", then the data. Stop rules are one line each
and fixed per role: the runner commits each task (`coding-loop/FR-002`),
stop at a stable point at the soft share (`coding-loop/FR-052`), end
with the closing note's JSON (`coding-loop/FR-033`); the reviewer's are
"write nothing" and "end with the verdict's JSON". The escalation rule
is one line: a question the files cannot answer goes into the closing
note's ask, never to a person directly. Data is what the role cannot
fetch with its tools: the handoff (`coding-loop/FR-033`) and, for the
reviewer, the inputs `coding-loop/FR-019` lists. Every role's fixed
text, rendered with empty data, stays under 25 lines, and a test holds
the field list, so a sentence of know-how added to the builder fails.
Alternative: keep instructions in Lagrange code (rejected by the
owner's decision recorded in `run-a-change-through-a-coding-loop`: a
second prompt restates the skill and drifts, and it cannot be
evaluated apart from a run).

### D5. Role skills and where a skill may come from

| Role | Skill (setting, default) | Source |
|---|---|---|
| planner | `plan:` `openspec-propose`; `replan:` `openspec-update-change` | the product |
| coder | `code:` `openspec-apply-change` | the product |
| reviewer | `review:` `lagrange-reviewer` | the gatehouse-openspec plugin |
| every session | `lagrange-lane-protocol`, named in the prompt | the plugin |

A skill is present when the worktree holds `.claude/skills/<name>/SKILL.md`
or a plugin the worktree's project settings enable provides it; a
plugin's skill is invoked by its qualified name
(`/gatehouse-openspec:lagrange-reviewer`). The invocation is the
prompt's first line, a slash command expanded by the agent CLI, so the
reviewer's tools stay Read, Grep and Glob. The fallback of
`coding-loop/FR-002` stays for a role whose skill is absent, and its
text is the thin prompt's fields. Each session's first run event names
every skill it was given, its source (worktree path or plugin and
version) and the SHA-256 of its directory's files in name order, so a
review and the parity check see which instructions ran.

## Parity table

Every behaviour of the loop, local against remote. "Host field" means
the value comes from the host profile (D1) or the machine and the
comparator normalises it (D3).

| Behaviour | Local (developer machine) | Remote (staging host, OS service) | May differ |
|---|---|---|---|
| `mix lagrange.loop` commands and flags | same | same | no |
| MCP tools (`coding-loop/FR-009`) | `mix lagrange.loop mcp` started by the chat | the same command over `ssh` | the transport line in the chat's MCP settings only |
| Process lifetime | `watch --detach` or a `launchd` agent | a `systemd` unit | service manager (host field); the command is `watch` in both |
| Paths: worktrees, scratch, logs | under `root` | under `root` | host field |
| Database | one per machine, `setup` | one per machine, `setup` | connection (host field) |
| `loop:` settings: gates, repairs, models, skills, batches, session budget, review rounds, staging rule | the base's `.gatehouse.exs` | the same file at the same commit | no |
| Machine budgets: lanes, plan, weekly tokens, reserve | profile or `loop:` | profile or `loop:` | yes, host field; `status` names the source |
| Agent CLI sign-in | the person's shell | the unit's environment file | yes, secret, never recorded |
| Role prompts | thin fields (D4) | the same bytes for the same inputs | no |
| Skills | worktree or enabled plugin | worktree or enabled plugin | no; source and hash are records, a different hash fails parity |
| Inbox and addressee table (`coding-loop/FR-054`) | runner code | runner code | no |
| Escalation list | runner code | runner code | no |
| Verdict record keyed by tree hash (`testing/FR-1034`) | `mix gatehouse.handback`, landing | same | no |
| Task commits and trailers | shared task commit | shared task commit | author identity and dates (host field) |
| Landing: archive, merge commit, compare-and-swap (`coding-loop/FR-020`, `FR-032`) | runner | runner | no |
| Review note (`coding-loop/FR-043`) | runner | runner | no |
| Gates (`precommit`, `prepush`, finish gates) | same commands | same commands | durations only (host field) |
| Staging deploy by rule (`coding-loop/FR-045`) | when `loop: [staging: [host:]]` is set | same | no; running one product's loop on two hosts is a non-goal |
| Push | only with `push: true` | same | no |
| Lane mode (`coding-loop/FR-127`) | until `lagrange_loop` loads, writes the same records (`coding-loop/FR-145`) | never | `driver` field (host field) |

## Risks / Trade-offs

- [A host on an older plugin] its skill hash differs and the session's
  run event shows it; the parity check fails on fixtures, and `status`
  names the skill versions per host. Upgrading the plugin is the
  operator's act.
- [A profile key a later draft needs] adding a key is a change to this
  spec's closed list, reviewed like any behaviour change, which is the
  point.
- [Two hosts deploy staging] a non-goal, not a guard; `status` on each
  names its host, and the staging tag names the commit it shipped.

## Migration Plan

Profile reader and `status` block first (no behaviour change with no
profile), then the prompt builder and skill resolution, then `setup`'s
units, then the parity scenario, then SCR-001's text once the owner
decides it.

## Open Questions

None.
