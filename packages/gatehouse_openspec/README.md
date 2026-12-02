# Gatehouse.OpenSpec

The OpenSpec process checks for [gatehouse](https://hexdocs.pm/gatehouse): each is a
`Gatehouse.Check` over a project's `openspec/` tree, and a gate lists the
ones it runs.

```elixir
{:gatehouse_openspec, "~> 0.1", only: [:dev, :test], runtime: false}
```

The package claims `openspec:` in `.gatehouse.exs`:

```elixir
[
  extensions: [Gatehouse.OpenSpec],
  openspec: [
    root: "openspec",
    trees: ["."],
    source_dirs: ["lib", "test/support"],
    unlinked: "unlinked_scenarios.baseline"
  ],
  mutation: [recorder: Gatehouse.OpenSpec.MutationRecorder]
]
```

| Check | Finds |
| --- | --- |
| `Gatehouse.OpenSpec.ChangeShape` | a directory under `changes/` with no `.openspec.yaml` |
| `Gatehouse.OpenSpec.ChangeFiles` | a file in an open change that is not a document, a grader or evidence (`change_files:` widens the set) |
| `Gatehouse.OpenSpec.Consumers` | a draft with no valid `level:`, or a platform draft whose `## Consumers` names fewer than two, or no cost or escape hatch (`consumer_roots:` adds sibling checkouts) |
| `Gatehouse.OpenSpec.Validity` | a change or spec `openspec validate --all` rejects |
| `Gatehouse.OpenSpec.Ids` | a requirement id claimed twice |
| `Gatehouse.OpenSpec.Status` | a change whose `status:` is missing, unknown or contradicts its tasks |
| `Gatehouse.OpenSpec.InferredDependencies` | a module an open change uses and another open contract adds, unreached through `depends_on`, and two contracts adding one module (blocking under `GATEHOUSE_ACTOR=agent`) |
| `Gatehouse.OpenSpec.ContractTestLocation` | a contract test filed where its change could edit it |
| `Gatehouse.OpenSpec.PendingGraders` | a `pending:` tag naming no open task |
| `Gatehouse.OpenSpec.ArchivedScenarios` | an archived contract test with no `promoted.tsv` row, a row naming a missing file, or a file left under an archived `contract/` |
| `Gatehouse.OpenSpec.ScenarioLinks` | a scenario no test keys, and a test key naming nothing |
| `Gatehouse.OpenSpec.CitedIds` | a namespace citing more requirement ids no spec holds than its `cited:` row; `CitedIds.Lowered` reports one under its row |
| `Gatehouse.OpenSpec.GraderRefs` | a grader's `source_of(Module)` naming a module no file defines |

| Task | Does |
| --- | --- |
| `mix gatehouse.openspec.check` | runs every check above in order |
| `mix gatehouse.openspec.ids` | lists requirement id collisions |
| `mix gatehouse.openspec.status` | lists, or fixes, change statuses |
| `mix gatehouse.openspec.roadmap [--json\|--markdown]` | prints the waves, states and milestones derived from change metadata; writes no file |
| `mix gatehouse.openspec.locks [CHANGE...] [--json]` | prints the shape and `writes:` locks each open contract implies, and each shape lock beside an unordered write lock |
| `mix gatehouse.openspec.id_next CAPABILITY` | prints the next free requirement id |
| `mix gatehouse.openspec.cited [--write]` | counts, or writes as `cited:` rows, the ids source cites and no spec holds |
| `mix gatehouse.openspec.records` | prints each ticked task's record, across the archive, whose path no longer exists; exits 1 on any |
| `mix gatehouse.openspec.ash_sync [--check] [--capability NAME]` | regenerates each capability's `contract.md` from the project apps' Ash domains (`ash_sync: [capabilities:, ceiling:]`) |
| `mix gatehouse.openspec.evidence [--check]` | replaces a dated incident paragraph the archive holds with an `Evidence:` line; names unanchored ones and broken links |
| `mix gatehouse.openspec.hygiene [--check]` | gives each living requirement an id and each scenario an anchor; reports requirements over five normative sentences |
| `mix gatehouse.openspec.archive_ready CHANGE [--verify]` | exits 1 printing each reason the change cannot be archived (`archive_ready: [verify:]` names the grader) |
| `mix gatehouse.openspec.scenario_skeleton ID [--action Mod.fun]` | prints a keyed test for a scenario that fails until written |
| `mix gatehouse.openspec.skills [--role loop\|operator] [--agents claude,cursor,codex,agents] [--scope project\|user] [--check\|--uninstall]` | installs the shipped skills for agent harnesses (see below) |
| `mix gatehouse.openspec.ash_verify CHANGE [--snapshot\|--strict\|--format json]` | grades the change's `contract.yaml` against the Ash DSL and its scenario tests: exit 0 satisfied, 1 remaining work, 2 scope creep, 3 cannot grade; settings under `openspec: [ash_verify:]` |

## Skills for agent harnesses

To run the orchestrator from a product, from a fresh clone to the first
chat in Claude Code or Codex, follow [the operator's guide](guides/orchestrator.md).

The plugin carries its skills under `priv/claude_plugin/skills/`, the one
source. `mix gatehouse.openspec.skills` copies them where each agent
reads skills: `.claude/skills/` for Claude Code (`claude`),
`.cursor/skills/` for Cursor (`cursor`), `.agents/skills/` for Codex CLI
(`codex`) and any client of the shared convention (`agents`). One copy
per folder; Cursor gets none of its own when `.claude/skills/` or
`.agents/skills/` is written, since it reads both. `--scope user` writes
under the home directory instead of the project.

Two roles split the shipped skills. `--role loop` (the default) installs
what the product declares in `.gatehouse.exs`, `skills: [only:
["lagrange-lane-protocol"]]`, or every skill when it declares none, and
records it in the tracked `.gatehouse/skills.json`: loop sessions and
clones get these. `--role operator` installs the rest as local-only
files, recorded in `.gatehouse/skills.local.json` and listed in a marked
block of `.git/info/exclude`; a target git tracks is reported `tracked`
and left.

A rerun writes nothing; a shipped update reaches a copy nobody touched.
A file it did not write, or one edited since, is reported and left, and
the run exits non-zero. A recorded file the role no longer wants is
removed while it matches its record. `--check` names drift (`missing`,
`outdated`, `edited`, `foreign`, `stale`, `tracked`, `unexcluded`) and
writes nothing. `--uninstall` removes only its own unchanged files.

At project scope, once `mix lagrange.loop` loads, the operator role also
adds the `lagrange-loop` MCP server to `.mcp.json` and `.cursor/mcp.json`,
keeping any other server, and writes `.codex/config.toml` when it is
missing; at user scope it prints the `claude mcp add` line.

## Process defaults

`priv/openspec/` holds the process the checks grade: the `lagrange` and
`lagrange-minimal` schemas, the `scr.md` and `question.md` templates, and the
process principles (`principles.md`). A repository states its own principles
in `openspec/principles.md` and selects a schema in `openspec/config.yaml`.

The `openspec` CLI finds a schema by name only, in `openspec/schemas/<name>/`,
then `$XDG_DATA_HOME/openspec/schemas/<name>/`, then its own package. It reads
no path from `config.yaml`. `mix gatehouse.openspec.schemas` links
`openspec/schemas` to the shipped schemas of whichever `gatehouse_openspec`
the project resolved (a sibling checkout, `LAGRANGE_PATH` or `deps/`), and
`mix gatehouse.openspec.check` repairs that link before it checks. Keep the
link out of git and run the task from `mix setup`; or set `XDG_DATA_HOME` to the package's `priv/` for one invocation, as
`Gatehouse.OpenSpec.Validity` does. A real
`openspec/schemas/<name>/` directory overrides the shipped schema of that name.
When `openspec/schemas` is itself a directory, the task links each shipped
schema it lacks inside it and removes nothing.

