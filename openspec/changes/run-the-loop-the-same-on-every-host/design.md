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

## Implementation notes

Decisions taken while implementing, with the reason for each.

- New modules (`HostProfile`, `TurnSlots`, `ServiceUnit`, `RolePrompt`)
  hold the new behaviour, so `lane/loop-start`, which edits the runner
  and the mix task in parallel, meets small hunks in shared files.
- The profile refusal sits in two places: the mix task loads the
  profile before every command, and `Runner.run` loads it again when a
  caller passes none, so no entry point skips it.
- The database comes from the profile, then `LAGRANGE_LOOP_DATABASE_URL`,
  then the default; `status` prints the URL with its password removed.
- The profile struct names the supplied keys `given`, and the status
  block prints them as `supplied`; a struct field named `supplied`
  collided with an option name the engine's surface baseline lists.
- A profile's `lanes` bounds turns through slot files under
  `<root>/turns`, one per running turn, holding the OS pid and the
  Erlang pid; a slot whose owner is dead is taken over. A waiting turn
  records `turn_waiting`. `watch` in `lane/loop-start` must hold the
  same slots when it merges.
- Worktrees default to `<root>/worktrees/<checkout name>/<run>`, so two
  checkouts on one machine root never share a run directory.
- `loop: [budget: [weekly_tokens:, reserve:]]` defaults to nil: nothing
  reads them until `pace-the-loop` lands; the profile replaces them and
  `status` prints them.
- Every loop test reads a profile path that holds no file, so a profile
  on the machine running the tests never reaches them.
- The service unit sets `MIX_ENV=dev`, the `PATH` that `setup` ran
  with, and the profile path; `mix` is resolved on that `PATH` when the
  unit is written. The systemd unit reads the token from
  `~/.config/lagrange/loop.env` (`EnvironmentFile=`, mode 600); the
  launchd agent has no file and relies on the agent CLI's own sign-in.
  `setup` prints the enabling commands and runs none of them.
- The skill invocation line opens only the prompts that start a task or
  a session; a repair or an answer continues the same turn's context and
  carries the fields without it.
- The coder's first stop rule joins "the runner commits" and "`git -C`
  with the worktree's absolute path" in one line, so the stop rules stay
  three as D4 lists them.
- The escalation rule sends a question into the closing note; the
  note's schema has no `ask` field, and adding one is a change to
  `coding-loop/FR-033`.
- The coder's `tasks` field holds the task in hand; the batch is the
  runner's to keep, and the next task arrives in its own prompt.
- The system prompt stays; it names the role and the closing note and is
  the same for every session, so it costs no cache.
- A skill's hash frames each relative path and body by their 64-bit
  sizes before SHA-256, so moving bytes between a name and a body
  changes the hash. The source is the worktree path or `plugin@version`
  (`unversioned` when the manifest has none).
- The `lagrange-lane-protocol` check runs in `Preflight` on the
  checkout, which the run's worktree is cut from; a run started with
  `preflight: false` skips it with the other checks.
- A task's close goes through `Worktree.commit_task/3`: it stages the
  worktree and calls `Gatehouse.OpenSpec.TaskCommit.commit/5` with the
  runner's environment. `commit/5` gained an `env:` option for it, so
  the commit hooks see `GATEHOUSE_ACTOR=runner` without the runner
  setting the variable for the whole VM, where loops run side by side.
- Plan, repair, stable-part, revert and archive commits keep their own
  subjects: none is one task's commit, and the shared function refuses
  a commit whose staged `tasks.md` does not tick the task it names.
- The merge of `lane/loop-start` renders a plan task as the planner's
  fields, so its invocation line names the change alone; a session's
  skill record names the skill the session invokes, the plan or replan
  skill on a plan run. `watch` and `plan` read the host profile, and the
  watch view sits under the profile's worktrees directory.
- The parity check reads run events, commits, inbox items, `status
  --json` and the prompt bytes the stub CLI kept. Each host makes two
  reads of the base the way a running `watch` makes them, through
  `Watch.tick` with the runner options the test needs: the first starts
  the approved change, which is reviewed, archived and landed; the
  second finds nothing to start and leaves the digest, so the inbox
  record is compared on every run. On the staging host the stub service
  manager makes both reads inside the unit's directory and environment.
- The staging tag waits on `deploy-a-stable-base-to-staging`, the only
  change that calls `mix host.deploy` from the loop and writes the tag;
  the verdict record (`testing/FR-1034`) and the review note
  (`coding-loop/FR-043`) wait on `review-and-land-a-finished-change`.
  The comparator knows their record kinds, so each joins the check when
  its writer lands; tasks 4.1 and 4.2 stay open until then.
- Commits are read in graph order: two commits made in one second on
  one host and in two seconds on the other would otherwise swap places
  under the landing's merge. A branch the landing removed is skipped;
  its commits are under the merge on the base.
- The commit id class covers the 12-character form the digest's reason
  quotes, the way the database id class covers the 8-character prefix of
  branch names; `closed_at` counts with the timestamps. Inbox items are
  sorted by kind, change, task and reason, never by an id.
- In the status record's profile block, `service` counts with the
  unit's name, since the unit is what `service` names; elsewhere a
  `name` key (a skill's, for one) is compared as is.
- Commit ids hash their author and committer dates, so the comparator
  names each commit by its place in the records and compares its tree.
- FR-142/S2's planted host difference is `repairs: 0` in the staging
  checkout's working copy of `.gatehouse.exs`: the loop reads its
  settings from the checkout, the base both hosts run on stays equal,
  and the first differing record is the run event, as S2 says.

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
