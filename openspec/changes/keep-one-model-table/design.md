## Context

`lagrange_model_access` (framework layer) prices tenant runs from `Catalog` (`packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex:40-82`, `price/3` at `:164-180`). `lagrange_loop` (library layer) weighs tokens with fixed shares (`packages/lagrange_loop/lib/lagrange/loop/weights.ex:11`). It classifies refusals by regex (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:276-279`), and it checks model entries only for a binary model name (`packages/lagrange_loop/lib/lagrange/loop/config.ex:840-846`). The layer rule forbids the loop from depending on model access (`ops/layers.exs:199-237`). A library package below both is the only place one table can live.

## Evidence

- Recorded week of coder calls, 217, seven days to 2026-12-09, from `price-each-call-by-its-model` design Evidence: 1,193,910,264 cache-read, 42,481,938 cache-write (all one-hour), 33,566 input and 9,400,553 output tokens.
- Old weights (1, 1.25, 0.1, 5): 119.39M + 53.10M + 0.03M + 47.00M = 219.5M weighted tokens.
- New weights, opus shares (input 1, one-hour write 2, read 0.05, output 5): 59.70M + 84.96M + 0.03M + 47.00M = 191.7M. Ratio 0.873.
- Rescaled defaults: `session_spend` 18 x 0.873 = 15.7, `change_spend` 72 x 0.873 = 62.9.
- The catalog prices `claude-haiku-4-5-20251001` at 1/5 and lists no Haiku 5.5. `price-each-call-by-its-model` cites Haiku 5.5 at 0.10/0.50 up to 100K and 0.50/2.50 above, with cache reads at 0.1x input. The table holds both rows.

## Goals / Non-Goals

Goals: one file to edit on a model release. Prices for all five classes. Tenant prices unchanged. Loop weights that track money.

Non-goals: see proposal.md.

## Decisions

- **D1. Rows per model id, family as a column.** Haiku 4.5 and 5.5 differ in price by 10x, so a row per family would be wrong for one of them. Aliases (`opus`, `sonnet`, `haiku`) resolve to the row the CLI serves today. The weekly-limit window belongs to the family, because Anthropic limits by family.
- **D2. A new package, not a module in either consumer.** Inside `lagrange_loop`, model access would have to depend on an Ash-heavy library. Inside `lagrange_model_access`, the loop would have to depend on a higher layer. A dependency-free package with one module costs a `mix.exs` and a layers line.
- **D3. Weights track price, and the walls are rescaled once.** `weigh-the-session-spend-by-token-price` meant weights to be price shares, and they no longer are: a one-hour write costs 2x input and is counted as 1.25x. Deriving them from the table fixes that for good. `price-each-call-by-its-model` kept the old weights because the walls were tuned on them. Rescaling the walls by the measured ratio (Evidence) keeps the recorded week's halts where they were, so the tuning survives.
- **D4. Tenant prices do not move.** The catalog keeps pricing input and output only, and `FR-083/S1` compares every price with a recording. Cache classes for tenants touch money and billing, and need their own change with the owner's word.
- **D5. Unknown models warn in the loop, refuse nowhere new.** The user rule says the platform does not refuse what it can tolerate. An unknown model still runs, unpriced as `FR-2166` and `FR-070` set. An effort the row does not accept would fail at the CLI anyway, so refusing it at load only moves the failure earlier, with a clearer message.
- **D6. Order.** `hold-only-the-model-a-weekly-limit-names` cuts held hours (4923 held minutes in the week to 2026-12-08), so it lands first, and task 3.2 points its family parsing at the table. `price-each-call-by-its-model` is a measurement and waits, so its `Prices.defaults/0` reads the table and holds no figures of its own.

## Risks / Trade-offs

- [The rescaled walls fit the recorded mix but not a different one] -> a session heavier in one-hour writes now halts earlier, and one heavier in reads halts later. Both move toward what the session costs, which is the purpose of the walls. `metrics --tokens` shows halts per week, and the guard below watches them.
- [A wrong price in the table misleads every reader at once] -> one place to fix. `FR-2167`'s comparison against the CLI's `total_cost_usd` flags a gap over 5% on every turn.
- [A new package adds workspace wiring] -> one `mix.exs`, one layers line and one codemap line. No runtime processes.

## Forward review

### Related changes

- `price-each-call-by-its-model`: gains this change in `depends_on`. Its default prices are read from the table.
- `hold-only-the-model-a-weekly-limit-names`: depended on. Its family parsing moves to `limit_family/1` (task 3.2).
- `weigh-the-session-spend-by-token-price`: depended on. Its weights' defaults become derived (D3).
- `route-each-task-by-its-tier`: its config refusal of "a model it does not validate" uses the table's rows (task 3.3).
- `declare-each-turn-kind-once`, `check-every-verdict-by-its-subjects`: independent.
- `route-each-task-to-the-cheapest-model-that-passes`: unrelated. It covers orchestrator dispatch.

### Options

One-way door: a new package in the public package list, which products depend on through the two consumers. The criteria are the layer rule, no tenant price change, and the least wiring.

| Option | Cost now | Cost at 10x models | Risk | Lines |
|---|---|---|---|---|
| New `lagrange_models` package (chosen) | one package | rows only | wiring | ~250 |
| Table in `lagrange_model_access`, the loop keeps a copy | none | two copies drift | drift, as today | ~0 |
| Table in `lagrange_loop`, model access depends down on it | none | Ash deps pulled into model access's graph | heavy deps | ~200 |

Switch if: a third library-layer reader appears that needs more than these figures. Then the package grows by a module, not a new one.

### Load and time budget

Compile-time map lookups. Under a microsecond per call.

### Complexity

O(1) per lookup. O(rows) once at compile time for the alias index.

### Resource bounds

None at run time: no processes, files or connections.

### Recursion and re-entry

n/a: pure functions over a constant.

### Failure and degraded mode

An unknown model: the loop weighs with the reference shares and logs a warning, and the catalog leaves it unpriced. Nothing stops.

### Security and tenancy

Tenant prices are unchanged by construction (D4, `FR-083/S1`). No secrets.

### Public interface

New: the `lagrange_models` package and `Lagrange.Models`. Changed: `Weights.defaults/0` values and a fifth class, and the `session_spend` and `change_spend` defaults. `loop: [budget: [weights:]]` with four keys stays valid.

### Observability

Metric `model_figure_copies`:
- Baseline: 4 copies on 2026-12-09 (proposal Why).
- Target: 1. A `git grep` for `usd_per_mtok`, `cache_read:` weights and `seven_day` regexes under `packages/` finds them only in `packages/lagrange_models/`.
- Guards: `FR-083/S1` green. Spend-wall halts per week on 217 within 10% of the two weeks before landing.

### Second and third step

Next: `FR-2166` prices calls from the table, and `FR-2168` holds by the table's families. Then the CLI driving and stream parsing that the loop and model access each keep: `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex` (529 lines) and `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex` (309) against `packages/lagrange_model_access/lib/lagrange/model_access/cli/args.ex` (357), `packages/lagrange_model_access/lib/lagrange/model_access/cli/stream.ex` (727) and `packages/lagrange_model_access/lib/lagrange/model_access/cli/events.ex` (813). Both build `claude -p` arguments and read the same stream-json events (usage, rate-limit rejections, result). A shared library-layer module for argument building and event parsing, beside this table, would remove the second copy. It is a change of its own, not a task here: about 2700 lines with different callers (tenant runs with grants and egress, loop turns with walls), so it is not small. At 10x models, rows stay hand-written: a provider feed would be its own change with a review step.

### Grounding

`packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex:40-82`,
`packages/lagrange_loop/lib/lagrange/loop/weights.ex:10-11`,
`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:276-279`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:784-846`,
`openspec/changes/price-each-call-by-its-model/design.md`.
