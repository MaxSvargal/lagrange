# Lagrange.Models

One table of model figures (`model-access/FR-082`), read by
`lagrange_model_access` for tenant prices and efforts and by `lagrange_loop`
for token weights, limit families and effort checks. It has no runtime
dependencies, so any package can read it.

Each row is one model id with:

- `family`: `opus`, `sonnet`, `haiku`, ...;
- `aliases`: the CLI aliases that resolve to it, each in one row only;
- `efforts`: the effort levels it accepts;
- `prices`: USD per million tokens for `input`, `output`, `cache_read`,
  `cache_write_5m` and `cache_write_1h`;
- optionally `above: {tokens, prices}`, the prices past a context size, and
  `fast`, the fast-output prices.

```elixir
Lagrange.Models.row("opus")                 # by alias, full id or provider id
Lagrange.Models.prices(row, 150_000)        # the prices at a context size
Lagrange.Models.shares()                    # opus prices over opus input
Lagrange.Models.limit_family("seven_day_sonnet")  # "sonnet"
```

Anything the table does not hold answers `:unknown`.

## Adding or repricing a model

Edit `@rows` in `lib/lagrange/models.ex`: add the row, and move an alias
when the CLI serves a new model under it. A new family also gets its
weekly-limit window in `@windows`. Nothing else changes: the catalog, the
loop's default weights and its config checks read the table. A product's
`loop: [budget: [weights:]]` still overrides the loop's weights.
