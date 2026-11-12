## Context

The platform ships about 190 Mix tasks and two shell scripts. They grew by
need, so names, flags, output and exit codes follow no one rule. The audit of
2026-11-13 is the input; every cited line was re-read before it was used. The
RESHER lines (`mix.exs:212`, `:213-262`, `tools/mix/tasks/`) are cited from
the audit and re-read at task 1.9.

## Decisions

### Convention table

| Kind | Namespace | Example |
|---|---|---|
| gates and steps | `gatehouse.*` | `gatehouse.run`, `gatehouse.step NAME` |
| changes | `openspec.*` | `openspec.approve`, `.show`, `.roadmap`, `.inbox` |
| the loop | `lagrange.loop <verb>` | `lagrange.loop pause stream:3` |
| the server | `host.*` | `host.converge`, `host.status` |
| generators | `lagrange.gen.*` | `lagrange.gen.page` |
| install or upgrade | `<pkg>.install`, `<pkg>.upgrade` | `lagrange_billing.install` |

A dot separates levels and an underscore separates words within a level.

### Flag convention

- Read-only by default. A write needs `--write`, `--commit` or `--apply`.
- `--dry-run` prints the plan and runs nothing. `--check` reads only and
  exits 1 on drift.
- `--json`: one JSON object per item on stdout, human text on stderr.
- `--by person|orchestrator`, `--base REF`, `--host NAME`: one parser
  (`Gatehouse.Cli`), same meaning everywhere.
- An unknown flag or subcommand prints usage and exits 64.
- Every git or remote write is named in the `@shortdoc` and in the output.

### Exit codes

| Code | Meaning |
|---|---|
| 0 | ok, or "<task>: nothing to <verb>" |
| 1 | finding or refusal |
| 10 | waits on a person |
| 12 | stuck |
| 16 | deceit |
| 20 | tooling failure |
| 64 | usage (unknown flag or subcommand) |
| 75 | environment |

`lagrange-prepush` uses 64 to 69 for its own errors and passes through the
code of the gate it ran.

### Renames and folds (migration list)

| Old | New |
|---|---|
| `lagrange_gen.gen.*`, `lagrange_gen.new` | `lagrange.gen.*`, `lagrange.gen.new` |
| `gatehouse.openspec.approve`, `.show`, `.roadmap` | `openspec.approve`, `.show`, `.roadmap` |
| `lagrange.loop inbox`, `gatehouse.needs_person`, `gatehouse.openspec.person` | `openspec.inbox` |
| `lagrange.loop metrics`, `gatehouse.sessions` | `gatehouse.metrics` |
| `gatehouse.openspec.bytes`, `ids`, `lock`, `archive_index`, `gatehouse.registries` | `gatehouse.step bytes`, `ids`, `lock`, `archive_index`, `registries` |
| `gatehouse.passed.import`, `gatehouse.passed.record` | `gatehouse.passed import`, `gatehouse.passed record` |
| `pause --staging`, `--unprioritized`, `--stream N`, `--change N` | `pause staging`, `unprioritized`, `stream:N`, `change:N` |

`openspec.*` is a rename of the existing `gatehouse.openspec.*` names; the
Mix names stay valid through shims. Removed only after a caller search:
`gatehouse.openspec.person`, `lagrange.install`, `lagrange_platform.install`,
`host.gateway`, `gatehouse.sobelow.migrate`, `gatehouse.debt.init`,
`lagrange_billing.upgrade`, `lagrange_storage.upgrade`.

### Migration plan

1. Release N: the new name works; the old name is a shim that does the same
   work, prints "use `NEW`" on stderr, exits with the same code, and names
   release N+1 in its `@moduledoc`. Docs, roles, the lane skill and usage
   rules switch to the new name in the task that adds it.
2. Release N+1: `cli_names` lists the shim as due; a task removes it.
3. A task never removes a name before `cli_names --callers NAME` prints
   nothing for the platform, the roles, the docs and the products' `mix.exs`.
   A caller found is renamed in the same task or becomes a follow-up task.
4. A flag rename follows the same two releases: the old flag is accepted
   with a stderr note, then refused with exit 64.

### Inbox without a checkout

`inbox` reads the files it needs with `git show HEAD:PATH` and `git
archive HEAD PATH` into a temporary directory, so the watch worktree is not
forced or cleaned. The stale-ask withdrawal moves to the watch tick, which
already owns the log; `status` and `inbox` mark the row stale and write
nothing.

### One alias, one gate

The shadow check (`verification/FR-1202`) compares an alias's steps with the
gate's steps of `.gatehouse.exs`. Wrapping an alias so it records a pass is
`record-a-pass-from-a-products-own-prepush`; this change only reports.

## Risks

- A shim hides a stale caller for a release; the stderr note and `cli_names`
  keep it visible.
- Moving withdrawal into the tick delays it by one tick (the interval of
  `watch`); `inbox` shows the row as stale meanwhile.
- Exit 64 on an unknown flag breaks a script that relied on being ignored;
  that is the point, and the one-release note in the migration plan covers
  flags that are renamed.
