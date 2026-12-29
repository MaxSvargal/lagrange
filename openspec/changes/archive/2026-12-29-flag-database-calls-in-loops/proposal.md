## Why

`read_then_filter` (`packages/gatehouse/lib/gatehouse/source_rules/ash_way.ex:91`) and `elixir_filter` (`ops/lib/gates/source_rules/core.ex:148`) match only a direct `Ash.read! |> Enum.filter` pipe. The audit `rsrules-1219` (2026-12-19) found the real misses in a product's reporting code: a ledger read once per page and then filtered and summed in Elixir, through a variable and a local helper, and nothing finds a database call inside an `Enum` callback. Owner 2026-12-14 (code economy): work the database can do stays in the database, and no database call inside a loop.

## What Changes

- `Gatehouse.SourceRules.DbInLoop`, a shipped rule module a product adopts by listing it (`testing/FR-12194`), with two rules:
  - `db_in_loop`: an `Ash` read or write, a `Repo` call, a call to a module of `source_rules: [db_in_loop: [modules:]]`, or a call to a function of the same file that makes one, inside an `Enum` callback or a `for` body.
  - `filter_after_read`: an `Enum` filter, reject, find, sum, reduce or count over a variable the same function bound from such a call (`=` or `<-`), directly or at the head of a pipe.
- A file is permitted by its `seams:` row with a reason; `db_in_loop: [baseline:]` counts today's hits per file and rule, so only new code fails, and a row only falls.

## Non-Goals

- Dataflow past one hop: rows passed as an argument to another function are not followed.
- Turning the rules on in Lagrange's own tree; `ops`' `elixir_filter` stays.
- Moving `ops`' counted-baseline code into gatehouse; the module carries its own short copy.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-12194`.

## Impact

- `packages/gatehouse`: `Gatehouse.SourceRules.DbInLoop`, its test, `usage-rules.md`, `CHANGELOG.md`, `api.snapshot`.
- Products: no change until they list the module.

## Consumers

- RESHER: at `8f0716b1d` the rules name 123 `db_in_loop` hits in 102 files and 67 `filter_after_read` hits in 48 files with `modules: [Resher.Ledgers]`, the two misses of its drill report (commit 66748a1f5) among them; the third passes its rows as an argument, past one hop.
Generic: no product is named; a product lists the module and names its own database-facing modules under `modules:`.

Cost: one rule module of about 200 lines and one test file.
Escape hatch: a product does not list the module, or permits a file in its seams row.
