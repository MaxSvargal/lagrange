## Context

The loop runs coder, planner and reviewer turns through
`Lagrange.Loop.Agent`, whose one implementation `Agent.Cli` runs
`claude -p` with stream-json output in the worktree as the loop's own
Unix account (`coding-loop/FR-7`). `coding-loop/FR-12` caps turns on
the machine; `coding-loop/FR-13` holds every loop on the machine on a
`:quota` refusal (`model-access/FR-066`) and resumes the same session at
the reset. `pace-the-loop-to-a-weekly-budget-and-tune-it-live` keeps one
weekly ledger per model, calibrates it from the plan shares the CLI
reports, and paces the loop to it. `run-the-loop-the-same-on-every-host`
gives each host a profile with a closed key list (`coding-loop/FR-140`)
and names each role's skill (`coding-loop/FR-144`), installed from the
gatehouse-openspec package's `priv/claude_plugin/skills/`
(`coding-loop/FR-128`).

On the shared server, `claude` is signed in under accounts `claude-a`
and `claude-b`, `codex` under `codex-a`, and an API key sits in the
service's environment file.

## Goals / Non-Goals

**Goals:** every configured credential adds lanes to the projects it is
granted to; a spent credential stops only itself; adding a harness is a
module that meets a stated contract; the orchestrator sees and steers the
pool within bounds.

**Non-Goals:** see the proposal.

## Decided

- **Provider terms.** On 2026-11-06 the owner confirmed that each
  provider's terms allow the configured use: two or more accounts
  serving one project, and one account serving several projects by
  grant. The owner's words, rendered in English: "Yes, I confirm. We are
  scaling." Decider: the owner. The loop does not check terms; a grant
  in the host profile is the configuration of that decision.

## Decisions

### D1. A provider is one credential, declared in the host profile

```elixir
# loop_host.exs
[
  tenant: "resher",
  lanes: 4,
  providers: [
    [name: "claude-a", kind: :claude_cli, account: "claude-a", lanes: 2, lanes_max: 3,
     plan: :max_20x, reserve: 0.25, grant: ["resher", "axonn"]],
    [name: "claude-b", kind: :claude_cli, account: "claude-b", lanes: 1, lanes_max: 2,
     plan: :max_5x, grant: ["resher"]],
    [name: "codex-a", kind: :codex_cli, account: "codex-a", lanes: 1, lanes_max: 2,
     weekly_tokens: 40_000_000, grant: ["resher"], models: [opus: "gpt-5-codex"]],
    [name: "api-1", kind: :api, key_env: "ANTHROPIC_API_KEY_1", lanes: 1, lanes_max: 1,
     grant: ["resher"]]
  ]
]
```

Keys of a provider: `name`, `kind`, `account` (a CLI kind's Unix
account, default the loop's own), `config_dir` (default the kind's
default under that account's home), `key_env` (an `api` kind's variable
name), `lanes`, `lanes_max`, `plan`, `weekly_tokens`, `weekly_turns`,
`reserve`, `grant`, `models`. The profile key `tenant` names the loop's
tenant, by default the product's application name. A provider serves
this loop only when `grant` names the tenant: the explicit grant
replaces any rule that a subscription serves only its owner. `models`
maps the loop's model names (`coding-loop/FR-22`) to the kind's own;
`claude_cli` and `api` map Claude names to themselves. A role runs on a
provider only when the provider maps the role's model.

The profile holds no secret: `key_env` names a variable, `status` shows
its name and whether it is set. With no `providers` key the loop builds
one provider `default`, kind `claude_cli`, the loop's own account,
`lanes` from the profile or `loop:`, granted to the loop's tenant. That
is today's loop, so `coding-loop/FR-12` and `FR-013` read as before.

The loop's `lanes` stays the cap on turns at once for the loop; a turn
needs room in both the loop's `lanes` and its provider's `lanes`.

Alternatives: providers in the product's `loop:` settings (rejected:
accounts and keys are facts of a host, `coding-loop/FR-140`); a provider
per Unix account with every harness it holds (rejected: one account may
hold a Claude and a Codex sign-in, each with its own limit and reset).

### D2. A kind is a module that meets the adapter contract

Each kind implements `Lagrange.Loop.Agent` and declares, for each item of
the contract, its mechanism. The loop checks the declaration and the
CLI's version against the versions the kind's recorded fixtures cover
when the profile loads; a provider whose kind declares no mechanism for
an item, or whose CLI version has no recorded fixture, is refused by
name and item, and the other providers serve (`coding-loop/FR-184/S3`).

| Item | `claude_cli` | `codex_cli` | `cursor_cli` | `api` |
|---|---|---|---|---|
| One turn from a prompt in a worktree, closing note to a schema (`model-access/FR-075/S1`) | `claude -p`, stream-json, `--json-schema` (today's `Agent.Cli`) | `codex exec --json` in the worktree, `--output-schema` | `cursor-agent -p --output-format stream-json`; note parsed from the last text and validated | the `:api` tier's tool loop with the loop's worktree tools |
| Only the named tools and MCP servers (`FR-075/S2`, `S3`) | `--strict-mcp-config` with an empty config, `--allowedTools` | the provider's `CODEX_HOME` with no `mcp_servers`, sandbox `workspace-write` | must show by fixture that the worktree's `.cursor/mcp.json` (`coding-loop/FR-131`) is not started; otherwise the kind is refused | only the loop's tool set; no MCP client |
| The product's guards (`FR-075/S4`) | project settings and their hooks, as today | none known: refused for a product whose settings hold a deny hook | its hooks file rendered to call the same hook commands, if its fixture shows them run | each tool call passes through the product's `PreToolUse` hook commands with the same JSON input |
| Usage limit as `:quota` with reset (`model-access/FR-076/S1` to `S3`) | `model-access/FR-066` | the usage-limit error event and its reset | the limit message; reset when named | HTTP 429 as `:rate_limit` with `retry-after`; a spend limit as `:quota` |
| Usage per turn (`FR-076/S4`, `S5`) | per-model usage on `result` | `turn.completed` usage | `:not_reported` unless a fixture shows usage | the response usage |
| Role skill in the harness's format (`coding-loop/FR-189`) | `.claude/skills/<name>/` | `AGENTS.md` in the provider's `CODEX_HOME` | `.claude/skills/` when its fixture shows headless loading, else `.cursor/rules/<name>.mdc` | skill text as the system prompt's head |

The table's CLI flags and events are candidates. Each is fixed by a
recorded fixture against a named CLI version in task 2.x before its kind
is offered; a cell that a fixture contradicts becomes "none" and the
item fails. The fifth row is the one exception to "or say it cannot":
`:not_reported` is a declared answer, and the ledger then counts turns
(D5).

The product's guards are a contract item beyond the five the owner named,
because `coding-loop/FR-7/S1` makes them hold for every coder turn and
a product's clean-room rule rests on them. A kind with no mechanism is
not refused everywhere, only for a product whose project settings hold a
deny hook, and `providers` says so.

`coding-loop/FR-53`'s hard limit asks `on_call` before each model call.
A kind whose events show no call boundary checks it between its events;
the kinds table records which, and `status` names it beside the
provider.

### D3. A CLI turn runs as the provider's account

The runner starts a CLI kind's turn as
`sudo -n -u claude-a /usr/local/libexec/lagrange-turn KIND`, which sets
`HOME`, the config directory, `PATH`, `GATEHOUSE_ACTOR=agent` and
`GATEHOUSE_LOOP`, and runs the CLI in the worktree. `sudo`'s `env_reset`
leaves out the loop's environment, so the turn holds no loop database
URL and no other provider's key. The worktree belongs to the loop's
group, with setgid directories, `umask 002` in the turn script and
`core.sharedRepository=group`, so the coder writes and commits and the
runner reads. The sudo rule (`loop-account ALL=(claude-a) NOPASSWD:
/usr/local/libexec/lagrange-turn *`) is the host's: written by
`deployment/FR-245` where a host repo exists, by the operator otherwise.
The loop checks it with `sudo -n -l` at configuration and refuses the
provider by name when it is missing. A provider with no `account` runs as
today, as the loop's own account.

This is also what lets `know-who-drives-the-loop` tell a person from a
coder: a coder no longer runs as the account that holds the loop's
database credentials. An `api` turn's tools run in the loop's process
and do not get that.

### D4. The pick

Before each turn the runner picks one provider for the role:

1. A turn of a batch already started stays on the batch's provider, so
   repairs and the answer turn resume the same session
   (`coding-loop/FR-33`).
2. Otherwise the candidates are the providers granted to the tenant,
   allowed by placement (D7), mapping the role's model, not held, with a
   free lane, and with the loop's `lanes` not full.
3. Among candidates: placement order first, then the lowest share of the
   provider's weekly allowance used, then the name. A provider without a
   calibration sorts after the calibrated ones, by turns this week.

No candidate means the turn waits, and `status` names each provider's
reason: not granted, refused at configuration, held until T, paused,
lanes full, placement, model. The pick is a pure function of the
providers' rows and the role, and a run event records its inputs and
choice, so `coding-loop/FR-66`'s replay reproduces it.

A `:quota` refusal holds the provider (`coding-loop/FR-186`). When the
reset is within `switch_after` (default 15 minutes), the batch waits and
resumes its session on the same provider at the reset, as
`coding-loop/FR-13` does. When it is later, or names none, the batch
ends there: the uncommitted diff stays in the worktree, the turn counts
against no repair bound, and the batch's remaining tasks start a fresh
session on the next pick, from the handoff `coding-loop/FR-33` builds,
whose check of the current tree runs again because the tree's hash
changed. A session never moves between providers; only the worktree
does.

### D5. Lanes, holds and the week per provider

`limits` gains `limits PROVIDER N`. A `:quota` or `:rate_limit` hold
names its provider; other providers keep starting turns. `pause
--provider P` and `resume --provider P` hold one provider by hand.
The ledger rows of `coding-loop/FR-60` gain the provider in their key;
calibration (`FR-061`), forecast and pace (`FR-062` to `FR-064`) run per
provider with the provider's `plan`, `weekly_tokens` and `reserve`, and
`status` sums them only where the units agree. A kind that declares
`:not_reported` writes a turn with usage `:not_reported`, counted against
`weekly_turns`; no tokens are estimated. A provider with neither
`weekly_tokens`, `weekly_turns` nor a calibration is shown unpaced: only
its lanes and its `:quota` hold bound it.

### D6. No persistent coder processes

A coder session stays one per batch and starts fresh; the runner keeps
no harness process between batches. Rejected: a long-lived coder per
provider that takes batch after batch.

- Context drift: a process that carries one change's reading into the
  next works from a context nobody chose. `coding-loop/FR-33` builds
  each session's context from files and git, so it is the same on every
  host and every provider.
- Grading per batch: the reviewer and the metrics of
  `coding-loop/FR-69` grade a batch against its session; one process
  across batches mixes the evidence.
- Crash recovery: a fresh session per batch is the unit the runner
  restarts after a crash or a host restart. A long-lived process holds
  state the runner cannot rebuild, and a dead one strands every batch
  queued on it.
- It also holds a lane while idle, which D4's pick cannot see.

### D7. Role placement

```elixir
loop: [
  placement: [
    planner: [kinds: [:claude_cli]],
    coder: [providers: ["claude-a", "claude-b", "codex-a"]],
    reviewer: [kinds: [:claude_cli, :api]]
  ],
  reviewer_apart: false
]
```

A role with no entry may run on any granted provider. A list's order is
the placement order of D4. `reviewer_apart: :provider` runs the
reviewer of a batch on a provider other than the batch's coder;
`:kind` on another kind. It is off by default. With it set and no
candidate apart, the reviewer waits, naming the setting. A placement
that names a provider the profile does not declare refuses `run` and
`watch` at start, naming it; a kind name is checked against the known
kinds.

### D8. One skill source, rendered per kind

The skill source stays the gatehouse-openspec package's
`priv/claude_plugin/skills/` (`coding-loop/FR-128`). Before a session,
the kind renders the role's skill into its format (D2's last row), into
the provider's config directory where the harness reads one, else into
the worktree with the path added to the worktree's `info/exclude`. A
rendered file is never edited; it is written again when the source's
hash differs. The session's first run event names the skill, the source
SHA-256 of `coding-loop/FR-144` and the rendered file's SHA-256.

### D9. The orchestrator sees the pool

`mix lagrange.loop providers` and the MCP tool `providers` list each
provider: name, kind, account, lanes busy and limit, state (`free`,
`busy`, `held until T`, `paused`, `refused: ITEM`), week use against the
allowance or turns, and forecast. The orchestrator may run `tune
PROVIDER.lanes N` with `N` up to `lanes_max`; past it the call is refused
naming the bound, because widening a bound is the person's edit of the
host profile (`coding-loop/FR-67`). Per-tenant priority on a shared
pool is `share-one-capacity-ledger-across-a-hosts-loops`.

### D10. Names other drafts align to

Stated for the sibling drafts on `lane/team-scale`
(`route-turns-by-measured-results` keys its arms by provider kind):

| Thing | Name |
|---|---|
| Provider kinds | `claude_cli`, `codex_cli`, `cursor_cli`, `api` (atoms in the profile; the same strings in events and `providers`) |
| Host profile keys | `providers`, `tenant` |
| Provider keys | `name`, `kind`, `account`, `config_dir`, `key_env`, `lanes`, `lanes_max`, `plan`, `weekly_tokens`, `weekly_turns`, `reserve`, `grant`, `models` |
| Default provider | `default`, kind `claude_cli` |
| Turn script | `/usr/local/libexec/lagrange-turn <kind>` |
| Loop settings | `loop: [placement:, reviewer_apart:, switch_after:]` |
| Commands and MCP tools | `providers`, `limits PROVIDER N`, `pause --provider`, `resume --provider`, `tune PROVIDER.lanes N` |
| Usage when a harness gives none | `:not_reported` |

## Reuse record

- `Lagrange.Loop.Agent` and `Agent.Cli`: the behaviour stays; `Agent.Cli`
  becomes the `claude_cli` kind unchanged.
- `Lagrange.ModelAccess.Backend.Refusal` with `:quota` and `:rate_limit`
  and `retry_after_ms`, and `Cli.Events` for stream readers.
- The `:api` tier of `lagrange_model_access` and its tool loop for the
  `api` kind.
- `coding-loop/FR-33`'s handoff for the switch; `FR-011` holds;
  `FR-066` run events for the pick's record.
- The ledger, calibration and controller of
  `pace-the-loop-to-a-weekly-budget-and-tune-it-live`, with one more key
  column.
- `mix gatehouse.openspec.skills`'s source and hashing for rendered
  skills.
- Not Oban queue limits for lanes, as `drive-a-loop-from-a-chat-within-limits`
  decided; the pick runs in the runner under the row lock of
  `coding-loop/FR-14`.

## Risks / Trade-offs

- [A CLI's output format changes] A kind is offered only for CLI versions
  its fixtures cover; another version refuses the provider by name at
  configuration, and the other providers serve.
- [A group-writable worktree] Every provider account of the loop's group
  can write every worktree of that loop. They are the loop's coders
  already; a provider granted to two tenants is in both groups, which
  is the grant.
- [A switch loses the session's reading] The fresh session starts from
  the handoff, as every batch does; the cost is one session's warm-up,
  paid only when a reset is more than `switch_after` away.
- [A provider that reports no usage] Its week is counted in turns, a
  coarse unit; `status` says so instead of a token estimate.
- [`api` tools in the loop's process] Their commands run as the loop's
  account. The `api` kind is offered for a coder only with the product's
  hooks applied (D2), and placement may keep it to the reviewer.

## Migration Plan

The `claude_cli` kind and the `default` provider first, with no
behaviour change. Then per-provider lanes, holds and ledger keys, with
the existing rows given provider `default`. Then the turn script and
accounts, then each further kind behind its fixtures. Rollback is
removing `providers` from the profile.

## Enforcement

A test per scenario over a fixture repository with scripted kinds, the
pick as a pure function with a property test, recorded fixtures per kind
and CLI version under `packages/lagrange_model_access/test/fixtures/`,
and an attended run with two accounts on a Linux host (task 4.2). The
configuration refusal runs in `Lagrange.Loop.Preflight`.

## Open Questions

None that blocks: the terms question is decided above, and the kinds
table's cells are settled by fixtures in the tasks.
