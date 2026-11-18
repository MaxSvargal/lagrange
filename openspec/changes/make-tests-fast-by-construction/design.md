## Context

What exists, read from the tree on the base `71398acf6`:

- `Gatehouse.Tests.Speed` reads the timing report a suite writes. It
  reports each file over two seconds with no `slow:` reason and a whole run
  over its `wall N` row of `dir/test.ceiling` by more than a fifth, and it
  never fails a run. `Gatehouse.Tests.SuiteChecks.ceilings/1` reads the
  `test.ceiling` rows.
- `test.ceiling` already carries the `wall` row of the default run and the
  `hygiene_<rule>` rows that `Gatehouse.SourceRules.TestHygiene` writes for
  each `LagrangeGen.TestHygiene` rule. It is a keyed ceiling
  (`bookkeeping: [kinds: [keyed: [...]]]` in `.gatehouse.exs`), so
  `Gatehouse.Bookkeeping.Raises` fails a row that rises without
  `# change: <id>`, and the change's design must name the file or key.
- `Gatehouse.Tests.Store.durations/2` returns the median of each file's
  recorded wall times, kept by `Gatehouse.Tests.Recorder`.
- `Gatehouse.Handback.run/2` merges the base into a throwaway worktree and
  runs `mix gatehouse.run prepush --json` there. It is where a trial merge
  already stands in for what a landing will be.
- `Gatehouse.Refusal` reads `priv/refusal_fixes.tsv`, and
  `Refusal.friction/1` gives the friction ledger its row.
- `LagrangeGen.TestHygiene` has the rules `sleep` and `polls`, both
  pointing at `LagrangeTestKit.Events.assert_event/2`.
- The kit has `DataCase` and `ConnCase` as `ExUnit.CaseTemplate`s that
  take `async:` through `use`, and no module for a wait on a state, a
  shared fixture or a converged container.

`report-cost-speed-and-quality-each-week` draws the weekly report, and
`learn-from-each-incident` keeps the lesson journal with its cap of two
drafts a week. `learn-agent-practices-from-run-metrics` (approved, on
branch `lane/learn-from-runs` and not yet in this base) adds a `waste`
source and `mix gatehouse.practices.propose`, which turns a signal into a
maintenance draft with its metric evidence. This change adds one source,
`slow`, to the same path.

## Goals / Non-Goals

**Goals:**

- A new test is async, shares its expensive fixtures and waits with a
  deadline because those are the easy things to write.
- A diff that makes a file slower is refused with the file's name and the
  way out.
- A file that stays slow becomes a draft without a person remembering it.

**Non-Goals:** the proposal's.

## Decisions

### 1. Defaults, with a ratchet instead of a sweep

`DataCase` and `ConnCase` read `Keyword.get(opts, :async, true)` and pass
the result to `ExUnit.Case`. A module with a tag in `serial_tags:` keeps
being serial: the `use` checks the module's `@moduletag` list at compile
time through `Module.get_attribute`, and `async: true` combined with such a
tag is refused (a test tagged `:real_schemas` in an async module already is,
see `data_case.ex`).

A flip of the default changes every module that says nothing. Task 2.2
rewrites those modules, mechanically, to `async: false` with no reason
first, so nothing changes behavior, and the flip lands second. The count
that results is the row `hygiene_sync_no_reason` of `test.ceiling`, and it
only falls. A module that moves to async lowers the row; a module that
adds `async: false` with no reason raises it and is refused until it gives
a `reason:` (which the rule does not count) or a `# change:` tail.

The rewrite of task 2.2 ran as a one-off script, kept in history rather
than in the change (`scr/001-a-script-kept-in-the-change-is-no-change-file.md`).
To rerun it from the repository root:

    git show 1eb411881:openspec/changes/make-tests-fast-by-construction/explicit_async.exs > <scratchpad>/explicit_async.exs
    elixir -pa _build/test/lib/lagrange_gen/ebin <scratchpad>/explicit_async.exs

On the tree of this change it prints `rewritten: 0` and leaves `git status`
clean.

Why a `reason:` and not a comment: the keyword is code a hygiene rule can
read with the AST and the kit can print in a serial lane's report.

### 2. `Within.until/2`

```elixir
LagrangeTestKit.Within.until(fn -> Queue.depth() == 0 end,
  label: "ready queue", timeout: 2_000)
```

It calls the function, and returns the value if truthy. Otherwise it pauses
10, 20, 40 ... ms, never longer than the time left, and calls again. At the
deadline it raises `ExUnit.AssertionError` with the label and the last
value. The clock and the pause are injectable (`clock:` and `pause:`), as
`LagrangeTestKit.Clock` already is, so its own tests wait for nothing.
It is for a state with no event. For one with an event, `assert_event/2`
stays the answer, and the `sleep` hint says both. `polls` matches by regex
`\bEventually\.`, `eventually(` and a hand-written monotonic deadline; the
name `Within.until` matches none of them (`testing/FR-1099/S4`), which is
why the helper is not called `eventually`.

### 3. `Fixtures.once/2`

```elixir
setup_all do
  LagrangeTestKit.Fixtures.once(:tree, build: &Tree.render/0, teardown: &File.rm_rf!/1)
end
```

It runs the builder in `setup_all`, returns `{:ok, tree: value}` so the
value is in every test's context, and registers `on_exit` for the teardown.
A builder that raises fails `setup_all`, which ExUnit reports once for the
module. The fixture is shared, so it is read-only for the tests; the
function's documentation says so, and a test that needs a copy makes one.
A fixture that must be written per test stays in `setup`.

The rule `setup_rebuilds` is the structure: it reads the AST for a `setup`
whose block does not use the context argument and calls a function named in
`tests: [fixture_builders:]` of `.gatehouse.exs`. The list starts with the
builders task 1.1 finds the slowest: it is a measured list, not a guess,
and a person adds a builder to it in the same change that adds the
builder (the hygiene rule's own test checks the list names real functions).
Considered: flagging every context-free `setup`. Rejected, since most are
cheap and the rule would be ignored.

### 4. `Converged`

`LagrangeTestKit.Converged.open/2` takes a spec map of four functions
(`up`, `converge`, `exec`, `down`), a `turn:` function and a `runner:`
for tests. A module calls it in `setup_all` and gets a handle in the
context, calls `Converged.check(handle, name, args)` in each test, and the
`down` is registered with `on_exit`. The `turn:` function returns
`{release, waited_ms}`; `Converged` puts `waited_ms` in the context, and the
recorder (`slim-the-docker-tier` Decision 5) reads it.

The kit does not depend on `gatehouse`, so the turn is passed in. A
Molecule module passes `&Gatehouse.HeavyRun.turn/2`-based function; a
different tier passes its own.

### 5. `time.ceiling` is a second file beside `test.ceiling`

`test.ceiling` is a hygiene file with one `wall` row. Per-file medians are
hundreds of rows in a big package, and their churn would bury the hygiene
rows in review, so they get their own file with the same row syntax
(`key value # change: id`) and the same keyed-ceiling rule. Rows:

- `wall:<tier> <seconds>`: `default` agrees with `test.ceiling`'s `wall`
  (which stays the source for the default run, as `testing/FR-014` has it;
  a test checks the two agree), and each other tier is a name from
  `ops/tiers.exs`.
- `median:<path> <ms>`: only for a file over two seconds, since a file
  under it has the default budget and needs no row.

`**/time.ceiling` joins the `keyed:` kind in `.gatehouse.exs`. The seed
(`mix gatehouse.time --seed`) writes a row for every file now over two
seconds at its measured median, each with a `# change: make-tests-fast-by-construction`
tail, so the ratchet starts from today and nothing fails on the first
day. `mix gatehouse.time --write` lowers a row to a measured value that
fell by a tenth, as `mix gatehouse.metrics --write` moves a target, and never
raises one.

### 6. The refusal is a step at hand-back, with a rerun

The step `time_budget` reads the gate's own recorded run (the durations
store the gate wrote a moment before) for the files the diff selects
(`mix gatehouse.affected` semantics), and compares each median with
`budget * 1.2`, the margin of `testing/FR-014`. A file over it is rerun
alone once with the same command the recorder uses. Over again: refuse.
Under: warn, as a load effect. A step that is not at hand-back
(`GATEHOUSE_HANDBACK` unset) reports and never refuses, so a plain
`mix precommit` does not become flaky on a busy machine.

`Gatehouse.Handback.check/4` sets `GATEHOUSE_HANDBACK=1` in the environment
of the gate it runs. That is a change to a file under `packages/gatehouse`,
not to a hook, so it needs no protected-path patch.

The refusal text is one row of `priv/refusal_fixes.tsv`:

```
time_budget.slower	make the test faster: wait with Within.until/2, build shared fixtures with Fixtures.once/2, run async, or open one converged container (docs/agents/testing-tiers.md#speed); or raise its row in time.ceiling with `# change: <id>`
```

Considered: failing the test run itself when a file is over its budget.
Rejected, since the same file is slow on a loaded laptop and fast on the
server, and a run that fails for that teaches people to ignore the failure.

### 7. The weekly path adds one source

`mix gatehouse.metrics` computes the list from the durations store and the
rows. For the follow-up it appends a `slow` row through the same journal
function `learn-from-each-incident` uses, keyed by file and ISO week so a
second report of the same week appends nothing (the signature carries no
week, but the row's date does, and the append checks it). Promotion is the
existing rule (three rows or thirty minutes in all). The draft text gains a
paragraph for the source `slow`, which `learn-agent-practices-from-run-metrics`
already structures for `waste`: it names the file, median and budget and the
four helpers. The cap of two drafts a week is shared, so this change
cannot flood the proposal flow.

`learn-agent-practices-from-run-metrics` is not in this base. Its tasks
that this change needs are the `propose` command and its `--write`. Task 6.3
is therefore the only one that waits for it, and a person can
land groups 1 to 5 without it.

### 8. Land in an order that proves itself

Group 2's rewrite lands before the default flips. The ceiling lands with
seeded rows before the refusal step is on. The refusal step lands
reporting only for one week (`GATEHOUSE_TIME_BUDGET=report`) and then
enforcing, with the week's reports in the measurement task.

## Reuse record

| Candidate | Use |
|---|---|
| `Gatehouse.Tests.Speed` and `test.ceiling` `wall` row (`testing/FR-014`, `FR-015`) | adopted; `Speed.budget/1` reads `time.ceiling` first and `test.ceiling` for the default run |
| `Gatehouse.Tests.Store.durations/2` and the recorder | adopted as the source of every median; no new timing store |
| `Gatehouse.Bookkeeping.Raises` and the keyed kind | adopted unchanged for `time.ceiling` |
| `packages/*/complexity.ceiling` row syntax | adopted |
| `Gatehouse.Handback` trial merge | adopted as the place the step refuses |
| `Gatehouse.Refusal` and `priv/refusal_fixes.tsv`, `Refusal.friction/1` | adopted |
| `Gatehouse.Tests.Closure.affected/3` | adopted for the files a diff selects |
| `LagrangeGen.TestHygiene` rules and `SourceRules.TestHygiene` `hygiene_*` rows | adopted; two rules added, two hints edited |
| `LagrangeTestKit.Events.assert_event/2` | adopted as the first answer; `Within` covers a wait with no event |
| `LagrangeTestKit.Clock` | adopted as the model for the injected clock |
| `LagrangeTestKit.DataCase` `:real_schemas` async guard | adopted as the model for the serial-tag guard |
| `mix gatehouse.metrics` (`report-cost-speed-and-quality-each-week`) | adopted; this change adds a table and a journal append |
| lesson journal, promotion and cap (`learn-from-each-incident`) | adopted; one source added |
| `mix gatehouse.practices.propose` (`learn-agent-practices-from-run-metrics`) | adopted once it has landed (task 6.3 waits for it), not copied; not a `depends_on` edge since 2026-11-16, as only task 6.3 needs it |
| Molecule run helper in `LagrangeHost.Molecule` | not adopted here; `slim-the-docker-tier` builds on `Converged` |
| a lint that fails a slow test in `mix test` | not adopted, see Decision 6 |

## Risks / Trade-offs

- **Async breaks a module that shared state by luck.** The rewrite in task
  2.2 makes every existing module explicit before the flip, so only new
  modules start async, and a new module that needs a shared resource says so
  in the PR that adds it. The tag `:machine_global` and `serial_tags:`
  keep their meaning.
- **A refusal on a noisy machine.** The rerun alone and the margin of a
  fifth absorb most noise. A file that is slow only when many things run
  is still reported, and the remaining refusal is the data that the
  budget row is wrong, which the `# change:` tail corrects with a name.
- **The medians drift upward unseen.** A median is over the store's
  history, so one slow run does not move it. A median that rose slowly is
  caught when the diff that selects the file runs it.
- **`time.ceiling` becomes busy.** It has a row only for a file over two
  seconds, and the seed keeps the count to what is slow today.
- **A weekly draft for a file that should be left slow.** The file keeps a
  `slow:` reason, which exempts it as `testing/FR-014` already does.

## Enforcement

`testing/FR-1098` to `testing/FR-1103` and `verification/FR-1150` are
tested in `packages/lagrange_test_kit/test/lagrange_test_kit/`,
`packages/lagrange_gen/test/lagrange_gen/` and
`packages/gatehouse/test/gatehouse/`, over fake runners, injected clocks and
fixture repositories. The step `time_budget` is a registered gate step, so
`mix gates.check` finds it. The row syntax is checked by the keyed
bookkeeping kind. The hygiene rules are rows of `LagrangeGen.TestHygiene`,
which `mix lagrange_gen.check_tests` and the platform's source-rules gate
both read.

## Open Questions

None blocking. For the person: the margin of a fifth is `testing/FR-014`'s;
whether a file should be refused at a tighter margin is a choice after the
first week of reports in task 7.1.
