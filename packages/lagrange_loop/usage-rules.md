# Lagrange.Loop usage rules

- List `Lagrange.Loop.Config` under `extensions:` in `.gatehouse.exs`; the
  `loop:` section sets the gate, the finish gate, repairs, batching, the
  session budget, the soft share and the models per role and blast radius.
- Run `mix lagrange.loop setup` once per machine; the database is
  `LAGRANGE_LOOP_DATABASE_URL`.
- Look at the plan before a run: `mix lagrange.loop run CHANGE --dry-run`.
- The loop commits each task once its check passes; the coder makes no
  commit of its own and never runs the gate as a command.
- Only `tier: :delegated_cli` runs; the agent CLI is signed in by the person
  who starts the loop, in the config it inherits: an exported
  `CLAUDE_CODE_OAUTH_TOKEN` (`claude setup-token`) or the default config.
  The loop keeps an inherited `CLAUDE_CONFIG_DIR`; one without a sign-in
  ends the run with exit 20 and "agent CLI not signed in".
- Exit codes: 0 converged, 10 waiting on a person, 12 stalled, 16 refused
  for gaming, 20 harness fault, 1 refused to start.
- Answer a parked task with `mix lagrange.loop answer RUN TEXT`; read a run
  with `mix lagrange.loop log` and the figures with `mix lagrange.loop status`.
- `status` and every answer of the MCP server stay within 16 KB
  (`coding-loop/FR-12244`); a cut one names the command that prints the whole.
  `status --section TITLE` prints one section in full, `status --json` all.
- Each turn, repair, verdict and outcome is also a `loop_*` event in
  `gatehouse/events.jsonl` under actor `loop`, read by `mix gatehouse.events`.
- `loop: [budget: [weights:]]` weighs five token classes: `input`,
  `cache_creation` (five-minute writes), `cache_creation_1h`, `cache_read`
  and `output`. The defaults are the opus price shares of
  `Lagrange.Models.shares/0`; a setting with the four older keys stays valid.
  Writes the stream does not split by TTL weigh as five-minute writes.
- `loop: [budget: [prices:]]` sets USD per million tokens by model key
  (`coding-loop/FR-2166`), a key per family (`opus`, `sonnet`, `haiku`) or an
  exact id, the longest key in the call's model id wins: `[input:, output:,
  cache_read:, cache_write_5m:, cache_write_1h:]`, with `above: N, beyond:
  [...]` for a context step. The defaults are the `Lagrange.Models` list
  prices (published 2026-11-03). Each `turn` event carries `cost` (the sum of
  its calls, each priced by its own model), `cost_unpriced_tokens` for a model
  no key matches, and `cost_gap` when `cost` and the CLI's `total_cost_usd`
  differ by more than 5% (`coding-loop/FR-2167`); a gap never stops a turn. (advisory: a figure for reading, no check can enforce its value)
- Config load refuses a model entry whose `effort` its `Lagrange.Models` row
  does not accept, and warns on a model the table does not know. A new model
  goes into `packages/lagrange_models` first.
- A model turn is a turn kind: one module under `Lagrange.Loop.Turn`, a
  product's own under `loop: [turn_kinds:]`, escalating on `loop: [ladder:]`.
  Details: `usage-rules/turns.md`.
