## Context

`Gatehouse.SourceRules.AshWay` matches one node at a time, so it sees `Ash.read! |> Enum.filter` but not a read bound to a variable, nor a read inside a callback. `Gatehouse.SourceRules.DbInLoop` reads each function body as a whole.

## Decisions

- D1: a separate module, adopted by listing it, so no product gains findings on a dependency bump.
- D2: a database call is an `Ash` read or write, a `Repo` call (less the calls that read nothing), a call to a configured module matched by the trailing segments of its name as written, or a call to a function of the same file whose body makes one.
- D3: dataflow is one hop: a variable bound by `=` or `<-` from a database call, used as the first argument of an in-memory `Enum` call or at the head of a pipe that ends in one, in the same function.
- D4: permission is the existing `seams:` row with a reason; the count lives in a `<rule>\t<path>\t<count>` baseline, a format `Gatehouse.Bookkeeping` already merges.

## Forward review

### Related changes

- Extends what `read_then_filter` (`testing/FR-026`) and `elixir_filter` (`review-code-quality-and-keep-work-in-the-database`) find; neither is changed.

### Options

Two-way door: a product that does not list the module sees nothing; dropping it from `modules:` turns it off.

### Load and time budget

One parse of each `lib` file per rule, cached by blob in the shared source cache: about 5 s cold for a product of 3000 files, near zero warm.

### Complexity

O(nodes) per function body; the local-helper set is one pass over the file.

### Resource bounds

No process, no store; the step's heap cap bounds each rule.

### Recursion and re-entry

A recursive helper that reads is a reader; recursion is not a loop and is not named.

### Failure and degraded mode

A file that does not parse yields no hit; the compile step names it.

### Security and tenancy

n/a: reads source files only.

### Public interface

`Gatehouse.SourceRules.DbInLoop.rules/1`, `in_loop/2`, `after_read/2`; the `source_rules: [db_in_loop: [modules:, baseline:]]` setting and the `db_in_loop` and `filter_after_read` seams rows.

### Observability

Each finding names the file, the line of the call or the `Enum` step, and the fix.

### Second and third step

Follow rows passed to a helper of the same file (two hops); move `ops`' counted baseline onto the same code.
