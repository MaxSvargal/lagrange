# Code quality

The pass after spec conformance (`coding-loop/FR-10144`). It asks what
Google's "What to look for in a code review" asks (design,
functionality, complexity, over-engineering) with the Ash and Ecto
answers to the questions that cost most in this stack. Read each library
file the diff stat lists in full, not only its hunks: duplication and an
existing helper only show in the whole file and its neighbours.

Every finding names the file, the line, and the smaller fix: the query,
declaration or existing function that replaces the code. "Could be
better" is not a finding.

## Severity

- **Blocking**: the change raises the cost of a hot path (a command, a
  tick, a request, a job that runs per row) or adds a copy of code that
  already exists.
- **Finding with its fix** (`"blocking": false`): the rest of this page.
- Formatting, names a linter takes, import order: skip, the gates own
  them.

## 1. Work the database can do, done in Elixir

The database filters, counts, sums, sorts, groups, joins and enforces
uniqueness over an index; Elixir does it after copying every row over the
wire and into the heap. Each pattern on the left is a finding; blocking
on a hot path or a table that grows.

| In the diff | The fix |
|---|---|
| `Ash.read!(R) \|> Enum.filter(...)`, `Enum.reject`, `Enum.find` | `R \|> Ash.Query.filter(...) \|> Ash.read!()`; `Ash.read_one` or `Ash.Query.limit(1)` for a find |
| `length(Ash.read!(q))`, `Enum.count(rows)` | `Ash.count!(q)`, `Ash.exists?(q)`; a `count` aggregate on the parent |
| `Enum.sum`, `Enum.max`, `Enum.group_by` over a read | an aggregate (`sum`, `max`, `count`, `list`, `first`) or `Ash.aggregate/3`; Ecto `Repo.aggregate` or `group_by` in the query |
| `Enum.sort_by` / `Enum.take` after a read | `Ash.Query.sort` and `Ash.Query.limit` |
| a value derived per row in Elixir after the read | a calculation (`calculate :x, :type, expr(...)`) loaded with the query |
| `Enum.each(rows, &Ash.update!/2)`, a `for` of `Ash.create!` | `Ash.bulk_create/update/destroy` with `return_errors?: true`, or an `update_all`-style atomic action |
| read, then create when missing | an upsert: `upsert?: true, upsert_identity: :name` |
| a uniqueness or range check in Elixir before the write | an `identity`, a `check_constraint`, a `validate` in the action |
| a read per item inside a loop (N+1) | one read with `filter(id in ^ids)`, a relationship `load`, or Ecto `preload` |
| a default filled in Elixir | `default` on the attribute or a database default |

## 2. Reads that grow without bound

- A read of a table that grows (events, items, holds, runs, logs, turns)
  with no filter by key, no time window and no limit, on any path a
  command or a tick runs, is blocking. Fix: the filter or window the
  caller needs; `Ash.Query.limit`; keyset pagination (`pagination keyset?:
  true`, then `page: [limit:, after:]`); `Ash.stream!` or Ecto
  `Repo.stream` in a transaction for a full pass a job must make.
- A new filter, sort or identity on a large table without the index it
  needs (`custom_indexes`, an identity's unique index, a migration's
  `create index`) is a finding with the index to add.
- Loading a relationship or a calculation the caller does not read is a
  finding.

## 3. Code that already exists

Before judging new code, search for what it duplicates: `Grep` the
function's verb and noun across `packages/*/lib`, read the module the
diff extends and its neighbours, and the extension points
(`mix gatehouse.tier --points`).

- A function, module or helper that an existing one provides: blocking
  when it copies it; name the existing one.
- A near-identical block in two places where one function or one
  declaration fits: blocking (it adds a copy).
- Hand-written code a Spark DSL section, an Ash extension, a change, a
  preparation, a validation or a calculation module declares: a finding
  naming the declaration.
- Dead code: a function nobody calls, a branch no input reaches, an
  option nobody passes.
- A module or function that could lose half its lines without losing
  behaviour (Google's "complexity": can a reader understand it quickly?).
- Over-engineering: an option, a behaviour, a config key or a layer for
  a need the change does not have.

## 4. Metaprogramming

- A macro, `__using__` or generated function belongs only where it
  removes repetition across three or more sites and the expansion stays
  readable. A macro where a function fits is a finding: name the
  function.
- Repetition across three or more sites that a declaration, a table in a
  module attribute or one comprehension over it would state once is a
  finding with that table.

## 5. Performance on a hot path

- Work repeated per item that could run once (a regex compiled in a
  loop, a config read per row, a file read per call): a finding.
- `Enum` chains over a large list where one `for` or one query does it:
  a finding when the list grows.
- A process, GenServer call or message per item where one batch fits: a
  finding.

## Sources

- Google engineering practices, "What to look for in a code review":
  design, functionality, complexity, tests, naming, comments, style.
- Ash docs: Aggregates, Calculations, `Ash.Query.filter`, Bulk actions,
  Upserts and identities, Pagination (keyset), `Ash.stream!`.
- Ecto docs: `Repo.aggregate`, `Repo.stream`, `insert_all` and
  `on_conflict`, preloading.
