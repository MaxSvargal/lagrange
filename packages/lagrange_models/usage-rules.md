# lagrange_models usage rules

The one table of model figures (`model-access/FR-082`): family, CLI aliases,
efforts, list prices per token class and weekly-limit windows. A model release
is an edit to `@rows` in `Lagrange.Models` and nowhere else.

## Entry points

- `Lagrange.Models.row/2` - the row of a model id, alias or provider id.
- `Lagrange.Models.rows/0` - every row, for tables and checks.
- `Lagrange.Models.family/1` - the family of a model key, or `nil`.
- `Lagrange.Models.prices/2` - a row's prices at a context size, past its `above:` bound.
- `Lagrange.Models.shares/0` - token-class price shares of the reference family.
- `Lagrange.Models.limit_family/1` - the family a rate-limit type names.

## Do not

- Copy model ids, prices or aliases into another package: read them here.
- Read `Application` env from this package; the table is compile-time data.
