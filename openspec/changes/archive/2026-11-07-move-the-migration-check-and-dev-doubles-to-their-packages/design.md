## Context

The verdict for every file of axonn's `apps/axonn/dev/` is design D1 of
`move-the-openspec-process-tasks-into-gatehouse-openspec`. This change
takes the five rows it marks "third draft". Each goes to the package that
owns the rule or behaviour it serves.

## Goals / Non-Goals

**Goals:**

- Every product can run the migration check against its own migrations.
- The platform checks its own `priv/base` comments and its own tier table.

**Non-Goals:**

- New migration rules. `deployment/FR-072` and `FR-090` stand as written.
- A shared fake for axonn's own behaviours (`Axonn.Design.Port`, the
  studio reader). They stay in axonn.

## Decisions

### D1. Verdicts taken here

| File under `apps/axonn/dev/` | Lines | To | Coupling removed |
|---|---|---|---|
| `mix_tasks/migrations.check.ex` | 134 | `lagrange_kernel`, with the classifier | the `(apps\|packages)/*/priv/repo/migrations` regex; `Gatehouse.ChangedFiles.root/0`; `git merge-base main` |
| `mix_tasks/lint.template_comments.ex` | 126 | `lagrange_gen` | `~r/Axonn\./`; `Application.app_dir(:axonn, "priv")` for the guide |
| `mix_tasks/openspec_check/tier_table.ex` | 255 | `lagrange_test_kit` | `AxonnWeb.BrowserCase`; the "at least 7 rows" floor; the doc path |
| `mix_tasks/docs.reads.ex` | 310 | `gatehouse` | the doc path regexes; `~/.claude-work/projects` |
| `fakes/hosting/sandboxes/fake.ex` | 67 | `lagrange_hosting/dev/fakes` | the `Axonn.` module name |

### D2. The classifier moves to the kernel

The check needs `MigrationClassifier`, a public module of
`lagrange_hosting`, which only axonn builds. Three homes were weighed:

| Home | Verdict |
|---|---|
| `lagrange_kernel` | Chosen. Every product builds it, it already owns `Lagrange.Platform.Migrations`, and `lagrange_hosting` depends on it, so publish keeps calling the classifier at run time. |
| `gatehouse` | Rejected. It is a dev and test dependency, and hosting's publish needs the classifier in a release. |
| `lagrange_host` | Rejected. The kernel depends on it with `runtime: false`, so it is not in a release, and it carries Ansible roles a release does not need. |

The module becomes `Lagrange.Platform.MigrationClassifier`. The hosting
name stays as a `defdelegate` marked deprecated for one release, under the
expiry rule of `expire-compat-packages-in-one-change`. The task takes
`--base <ref>` (default: the merge base with `main`) and the migration
glob from `--paths`, defaulting to `priv/repo/migrations` of each app of
the project. It does not read `gatehouse`, which the kernel has only in
test.

### D3. The comment check keeps the rule and drops the names

`design/FR-318` is axonn's requirement, and its intent is general: a
comment in generated code speaks to the agent editing that application.
The package task forbids `materializ` and `scaffold` and takes more
patterns from `--forbid <regex>` and a guide file from `--guide <path>`.
Axonn passes `--forbid 'Axonn\.'` and its guide; Lagrange runs it bare
over `priv/base` in precommit.

### D4. The tier table reads the registry, not a product's case module

The check compares the table in a doc (`--doc`, default
`docs/agents/testing.md`) with `LagrangeTestKit.Tiers.all/0` and fails on
a row that differs, naming it; `--write` rewrites the table. The
`AxonnWeb.BrowserCase` special case and the minimum row count go: the
registry is the whole truth (`testing/FR-031`).

### D5. The read count is a report

`gatehouse.docs_reads` reads the transcripts of every directory under
`$CLAUDE_CONFIG_DIR/projects` (default `~/.claude/projects`) and any
`--projects <dir>`, whose name starts with the repository's escaped path,
and counts reads of the files `.gatehouse.exs` names under `docs:` plus
`openspec/specs/*/spec.md`. It never fails a gate and writes nothing.

### D6. The double is scoped to its test

Axonn's double keeps one global ETS table keyed by sandbox ref, so two
async tests that share a ref see each other's failures. The package double
keeps the `Lagrange.Fake` contract (`verification/FR-007`): what a test
scripts belongs to its process and the processes whose `$callers` lead
back to it, and `reset/0` and `calls/1` come with it. Axonn's tests keep
passing, because each already uses its own ref.

## Risks / Trade-offs

- Moving a public module breaks a product that calls
  `Lagrange.Hosting.Publish.MigrationClassifier` directly; the delegate
  covers one release, and only axonn's `migrations.check` calls it today.
- The sandboxes double has one consumer outside the platform. It ships
  because the behaviour declares a callback no production module can
  serve, so every product that tests release failure would write one.
- `deployment/FR-235`, `platform/FR-217` and `hosting/FR-007` sit above
  ids other open lanes hold (`deployment/FR-234`, `platform/FR-216`,
  `hosting/FR-006`) rather than at `mix gatehouse.openspec.id_next`'s
  answer on this branch, which those lanes already took.
  `verification/FR-1076` is `id_next`'s.
