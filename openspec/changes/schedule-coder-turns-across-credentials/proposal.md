## Why

The owner's requirement of 2026-11-06: several projects run endless loops
on one Linux server, and agent CLIs are signed in under several Unix
accounts there. The owner decided the same day that one project may be
worked by two or more accounts, that any harness on the server counts
(Claude Code, Codex, Cursor), and that every account configured that way
is available to the scheduler and the orchestrator.

The loop has one pool. `coding-loop/FR-012` limits coder turns on the
machine, `coding-loop/FR-013` holds every loop on the machine when one
turn meets a spent subscription, `coding-loop/FR-060` keeps one weekly
ledger per model, and `coding-loop/FR-007` runs the coder only through
the Claude CLI as the loop's own account. A second subscription on the
same server cannot add a lane; its limit, when spent, stops the work the
first could still do; and a Codex or Cursor account cannot serve at all.

## What Changes

- **Capacity providers** (`coding-loop/FR-176`). A provider is one
  credential: a CLI signed in under a named Unix account and config
  directory, or an API key named by an environment variable. Each has a
  kind (`claude_cli`, `codex_cli`, `cursor_cli`, `api`), its own lanes,
  its own `:quota` hold and its own weekly ledger. A provider serves a
  tenant's loop when the host profile grants it; a grant may name
  several tenants. With no providers declared, one `default` provider of
  kind `claude_cli` is today's loop.
- **One adapter contract per kind** (`model-access/FR-075`,
  `model-access/FR-076`, `coding-loop/FR-181`): run one turn from a prompt
  in a worktree; run only the tools and MCP servers the loop names, so
  the loop's own MCP server stays out of the coder's reach; keep the
  product's guards; read a usage limit as `:quota` with its reset time;
  report each turn's token usage or declare that it cannot; load the
  role's skill in the harness's own format from the one versioned skill
  source. A kind that misses an item is refused at configuration, by
  name. Adding a kind adds a module, not a scheduler change.
- **A deterministic pick before each turn** (`coding-loop/FR-177`). The
  runner keeps a batch on the provider it started on, and otherwise
  takes the first free provider by placement, week share and name.
  Coder sessions stay one per batch and fresh; no coder process outlives
  its batch. A `:quota` longer than `switch_after` ends the batch, and the
  rest starts fresh on another provider from the loop's handoff.
- **Per-provider lanes, holds and ledgers** (`coding-loop/FR-178`,
  `coding-loop/FR-179`). A spent provider holds itself, not the machine.
  The weekly ledger, calibration and pace run per provider; a kind that
  reports no usage counts turns against `weekly_turns`, never estimated
  tokens.
- **Role placement** (`coding-loop/FR-180`). `loop: [placement:]` may pin
  a role to kinds or providers; `reviewer_apart:` (off by default) runs
  the reviewer on another provider or kind than the batch's coder.
- **The orchestrator sees the pool** (`coding-loop/FR-182`). A
  `providers` subcommand and MCP tool list each provider's state, lanes
  and week; the orchestrator may set a provider's lanes within its
  bound, and widening the bound stays the person's.

## Non-Goals

- Long-lived coder processes that take batch after batch. Rejected in
  the design (D6): context drift, grading per batch, crash recovery.
- Sharing one ledger between several products' loops on a host. That is
  `share-one-capacity-ledger-across-a-hosts-loops`; this change keeps
  each loop's providers in its own database.
- Per-person budgets. A grant names tenants, not persons.
- Signing a CLI in, rotating keys, or buying plans. A provider is
  configured after its account is signed in.
- Checking providers' terms. The owner decided on 2026-11-06 that the
  configured use is allowed (design, "Decided").

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-176` to `coding-loop/FR-182`.
- `model-access`: adds `model-access/FR-075` and `model-access/FR-076`.

## Impact

- `packages/lagrange_loop`: providers in the host profile, the kind
  modules behind `Lagrange.Loop.Agent` (`Agent.Cli` becomes the
  `claude_cli` kind), the pick, per-provider lanes, holds and ledger
  rows, role placement, rendered skills, the turn script that runs a
  turn as the provider's account, `providers` and `tune PROVIDER.lanes`.
- `packages/lagrange_model_access`: the `codex_cli` and `cursor_cli`
  harness kinds' event readers, their refusal and usage readers, and the
  `:not_reported` usage value.
- Spec Change Requests: `coding-loop/FR-007` on
  `run-a-change-through-a-coding-loop` (other kinds than the Claude
  CLI); `coding-loop/FR-013` on `drive-a-loop-from-a-chat-within-limits`
  (a `:quota` holds its provider, and a long one moves the batch);
  `coding-loop/FR-060` and `FR-061` on
  `pace-the-loop-to-a-weekly-budget-and-tune-it-live` (per provider);
  `coding-loop/FR-140` and `FR-144` and the non-goal on other CLIs on
  `run-the-loop-the-same-on-every-host` (keys `providers` and `tenant`;
  skills in each kind's format).

## Consumers

- RESHER: its loop draws on two Claude accounts and one Codex account on
  the shared server. Cost: a `providers:` block in the host profile and
  one sign-in per account. Escape hatch: no `providers:` key keeps
  today's single Claude CLI.
- axonn, Reelsberry: the same server's other tenants. Cost: none until a
  provider grants them.
