# Gatehouse

Gates for a Mix project. A gate is a list of named steps; each step runs a
command, names the steps it needs and says how to fix what it reports.
`mix gatehouse.run precommit` runs the steps a diff reaches side by side,
prints a summary and records what passed.

```bash
mix igniter.install gatehouse
```

Or add the dependency and write `.gatehouse.exs` yourself:

```elixir
{:gatehouse, "~> 0.1", only: [:dev, :test], runtime: false}
```

The project's `.gatehouse.exs` holds its config, read like `.credo.exs`:

```elixir
[
  gates: [
    precommit: [:compile, :"deps.unlock", :format, :quarantine],
    prepush: [:compile, :"deps.unlock", :format, :quarantine, :"test.affected"]
  ],
  tests: [sources: ["lib/**/*.ex"], tests: ["test/**/*_test.exs"], globals: ["config/*.exs"]]
]
```

`gates:` takes either that keyword of built-in step names and
`{name, check_module}` pairs, or a module implementing `Gatehouse.Gate`.

Three built-in steps read a section of their own and check nothing without it:

```elixir
[
  gates: [precommit: [:compile, :ash_codegen, :source_rules, :sobelow], prepush: [:sobelow]],
  ash_codegen: [projects: [{"apps/shop", [:shop]}]],
  sobelow: [projects: "apps/*", precommit_cap: 4],
  source_rules: [
    modules: [Gatehouse.SourceRules.AshWay, Shop.Rules],
    exclude: [~r{/test_kit/}],
    lib: "apps/*/lib/**/*.ex",
    tests: "apps/*/test/**/*.exs",
    seams: "ops/seams.exs"
  ]
]
```

`tests: [retired_helpers: [{key, matcher, replacement}]]` names the test
helpers a product retires; each key's row in `retired_helpers.ceiling`
(`<key> <count>`, beside `test.ceiling`; a commented row is not checked) only
falls. The `retired_helpers` step fails on a count over its row, on a changed
test file that gains a call, and on a row raised without `# change: <id>`
(`testing/FR-1838`). It keys no test. The matchers and an example:
`packages/lagrange_test_kit/guides/migrating-a-product.md`, section 8.

| Task | Does |
| --- | --- |
| `mix gatehouse.run GATE` | runs a gate's steps |
| `mix gatehouse.fix` | runs the fixes of the steps that failed |
| `mix gatehouse.table` | writes the gate table to `_build/docs/` and fails on a step with no fix; `mix gatehouse.brief --gates` prints it |
| `mix gatehouse.affected` | runs the tests whose source closure a diff reaches |
| `mix gatehouse.lanes` | runs test lanes side by side |
| `mix gatehouse.heavy` | runs a command as the machine's one heavy run |
| `mix gatehouse.quarantine` | runs quarantined tests and checks their tags |
| `mix gatehouse.durations` | prints recorded test durations |
| `mix gatehouse.flake.rate` | prints the flaky tests from flake events and run counts |
| `mix gatehouse.mutate` | mutates the clauses a diff touches |
| `mix gatehouse.migration_report` | measures a test migration, base against tip, and fails a slower, flakier or weaker one |
| `mix gatehouse.doc_rules` | checks that each rule in the agent docs cites a check |
| `mix gatehouse.push` | pushes HEAD, and when the remote branch moved, rebases onto it and pushes again, at most three times |
| `mix gatehouse.githooks` | points `core.hooksPath` at the hooks this package ships |
| `mix gatehouse.complexity` | reports each package measure above its `complexity.ceiling` row |
| `mix gatehouse.deprecations` | reports each deprecation past its removal date or with none; `--fail-after DAYS` fails on one later than that |
| `mix gatehouse.deps_audit` | fails on a retired package or advisory that `deps.accepted` does not name |
| `mix gatehouse.registries` | fails on a queue, config key, env var or test subject declared and unused, or used and undeclared |
| `mix gatehouse.graph` | checks the graph's edges against layers, contexts and baseline |
| `mix gatehouse.brief` | prints what an agent needs to edit one context |
| `mix gatehouse.codemap` | writes the codemap's package and context tables to `_build/docs/`; `mix gatehouse.brief --codemap` prints them |

The `pre-commit` hook runs each step it starts in a process group of its
own, and ends that group when the commit's git process is gone or the hook
gets `SIGHUP`, `SIGINT` or `SIGTERM` (`testing/FR-2141`). A step that waits
on Mix's build lock, printing nothing after `Waiting for lock on the build
directory (held by process P)`, prints a status line naming P each
`GATEHOUSE_LOCK_WAIT_S` seconds (default 300) and after six of them is
ended and the commit is refused with exit 75 (`gates/FR-1997`). The refusal
names P's command line, age, working directory and parent, and gives
`kill <P>` only when P's parent is gone. The hook never signals P
(`testing/FR-2142`).
