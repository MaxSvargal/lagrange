## Context

The loop picks the reviewer's model by the tiers of the change's tasks
(`coding-loop/FR-2157`, `coding-loop/FR-2165`), not by what the diff
touches, and its reviewer prompt (`Lagrange.Loop.Finish.prompt/3`) told
the reviewer to block only on spec conformance.

## Decisions

- D1. Library code is a path with a `lib/` segment ending in `.ex`, the
  layout of every package and product; tests (`.exs`, `test/`) are not.
- D2. The read floor counts `Read` tool calls of the review turn from its
  stream events (`Lagrange.Loop.Agent.Stream.calls/1`); it turns only a
  `pass` into `unknown`, so a `block` with few reads still stands and the
  existing second-session rule of `unknown` asks once more.
- D3. The scripted reviewer of the fixture (`Fixture.verdict/2`) reads ten
  files, as a real review does, so the floor holds the suites' reviews.
- D4. The rule lives in `Ops.Gates.SourceRules.Core` beside `no_root_walk`
  and shares its per-file count baseline; the baseline code is one
  function over a table of the two rules, not a copy.
- D5. There is no "review" capability; the reviewer's requirements live in
  `coding-loop` with `coding-loop/FR-019`.

## Risks / Trade-offs

- An opus review costs more than a sonnet one; only diffs of library code
  pay it, the diffs the vitals regression came from.
- The rule sees only a read piped or passed straight on; a read bound to
  a variable first and filtered later is left to the reviewer.

## Forward review

### Related changes

- `brief-thin-tasks-for-sonnet` and `route-each-task-by-its-tier`
  (`coding-loop/FR-2157`, `coding-loop/FR-2165`): extended; the light
  reviewer now also needs a diff without library code.
- `check-access-in-every-review-and-task-record`: a parallel review pass on
  access; this change adds code quality and touches no access rule.

### Options

Two-way door: the routing rule, the floor and the rule can each be
removed; the baseline file goes with the rule.

### Load and time budget

One `git diff --name-only` and one `git diff --stat` per review; the rule
is one AST walk per `lib` file, cached by blob like every source rule.

### Complexity

One clause in `review_role`, one function in `Finish`, one in
`Turn.Review`, one rule table entry and three predicates in `Core`.

### Resource bounds

The stat is bounded by the changed files; the prompt's diff keeps its
60 KB cut.

### Recursion and re-entry

None; a re-asked review is the existing second session of `unknown`.

### Failure and degraded mode

A second shallow pass stays `unknown` and goes to the orchestrator, as
any second `unknown` does.

### Security and tenancy

None: no data, access or tenant path changes.

### Public interface

`Lagrange.Loop.Finish.library_files/2`; the source rule name
`elixir_filter`; the review context key `:library_files`.

### Observability

The `reviewed` event records the model of each review and the turn
events their tool calls; a read-floor `unknown` carries a finding naming
the reads and the library files. `mix gatehouse.step source_rules` names
each new hit.

### Second and third step

Second: a rule for a whole-resource read (`Ash.read!(Resource)` with no
filter or limit) on command and tick paths, the shape of `vitals.ex` the
straight-pipe rule does not see. Third: the loops work the baseline down
to zero.
