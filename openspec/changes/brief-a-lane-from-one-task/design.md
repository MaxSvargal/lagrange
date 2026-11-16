## Context

`mix gatehouse.brief` lives in `gatehouse` (`packages/gatehouse/lib/gatehouse/brief.ex`).
`main/3` takes a context name, `--change <id>`, `--gates` or
`--codemap`. `Gatehouse.Brief.Change` (`brief/change.ex`) scans a
change's `tasks.md` and the Impact section of its proposal for paths,
maps each to a context under the `brief:` section's `trees:`, and
prints each context's brief, the doc rules on its paths and the gate
verdict format. `Gatehouse.Brief.gates/3` gives the `precommit` steps
whose scope covers a list of files, through `Gatehouse.Planner`.
`Gatehouse.Readonly` (`readonly.ex`) holds the `readonly:` globs of the
working tree and of the base. `gatehouse` has no YAML dependency;
`gatehouse_openspec` has one and depends on `gatehouse`, not the other
way round.

## Goals / Non-Goals

**Goals:**
- One command gives a lane what one task needs, as the artifacts word
  it, and nothing else.
- Its output can be pinned by a golden test and pasted into a prompt.

**Non-Goals:**
- Parsing YAML or Markdown into models. The brief slices text.
- Any network, git or compile step beyond what `--change` already does.

## Decisions

### D1. `Gatehouse.Brief.Task` in `gatehouse`, slicing text

The reader sits beside `Brief.Change` and reuses its path-to-context
map and `Brief.gates/3`. It reads files as text and cuts sections by
their headings, never by a parser, so `gatehouse` keeps no YAML
dependency and the brief prints exactly what the artifact says.
Alternative: a `gatehouse_openspec` task (`mix gatehouse.openspec.brief`)
using `Gatehouse.OpenSpec.Tasks` and the YAML contract reader.
Rejected: the lane protocol already names `mix gatehouse.brief`, and a
product with `gatehouse` alone could not run it. The cost is a small
task-line reader in `gatehouse`; `Gatehouse.OpenSpec.Tasks` stays the
reader for the process checks.

### D2. What a task cites and names

From the task's line and its indented lines, in order of first mention:

- A requirement id `<capability>/FR-<n>`, a scenario id
  `<capability>/FR-<n>/S<k>`, and a run `` `S<a>` to `S<b>` `` or
  `` `S<a>` and `S<b>` `` after a scenario id, which cites that
  requirement's scenarios `a` to `b` or `a` and `b`. A bare `FR-<n>`
  (with or without "spec") resolves in the change's delta capabilities
  when exactly one holds it.
- A decision `D<n>` (also "design D<n>"), cut from the change's
  `design.md` from a heading `### D<n>.` or a paragraph starting
  `**D<n>.` to the next one or the next `## ` heading. A `D<n>` that
  follows another change's name in the same sentence is that change's
  and is not cited.
- A resource: a backticked module the change's `contract.yaml` lists
  under `resources:`, by full name or by a last segment only one listed
  resource has; or a path under a `brief:` tree's lib directory whose
  camelized form is a listed module. Its entry is cut from its
  `- module:` line to the next entry or the next top-level key.
- A path: what `Brief.Change`'s path pattern finds in the task text.

### D3. Where a requirement's text comes from

The change's delta spec is read first: an ADDED or MODIFIED block of
the id is printed from there. Otherwise the block is cut from
`openspec/specs/<capability>/spec.md`, from its `### Requirement:`
line to the next one or the next `## ` heading, and the scenarios not
cited are dropped by their `#### Scenario:` headings. A REMOVED block
of the delta is printed with its reason, since a task that cites a
removed id is usually deleting its code.

### D4. Output

Text, sections in the order of `testing/FR-1287`, each with a fixed
heading (`Task`, `Requirements`, `Design`, `Contract`, `Gates`,
`Read-only`, `Commit`, `Unresolved`); an empty section prints `none`.
Paths are relative to the root. `Read-only` lists the `readonly:`
globs (working tree and base, through `Gatehouse.Readonly`), the
change's `contract.yaml` and `contract/`, and, when
`openspec: [ash_verify: [mechanisms:]]` is set, the mechanism table's
path. `Commit` is `mix gatehouse.openspec.task_commit <change> <task>`.
`--json` holds the same sections as keys, each a list of
`{id, source, text}` with `source` the relative path and first line.
JSON keys are written in a fixed order, so the bytes are stable.

### D5. How the lane protocol uses it

`lagrange-lane-protocol`'s Budget section changes from "read what the
change and your brief name first; `--change` prints the brief" to:

> Before each task, run `mix gatehouse.brief --task <change> <task>`
> and work from its output. Open a full artifact only for an item the
> brief lists under `Unresolved`, or when the task says to read one.

The eval set gains one case: given a lane prompt for one task, the
session's first tool call is the task brief, and it reads no full
artifact the brief already printed. The runner may paste the same text
into a task prompt; that is the loop's choice and needs nothing here.

### Enforcement

`testing/FR-1288`'s scenarios pin the output: a golden test on a
fixture change, run in `gatehouse`'s suite, fails on any byte that
moves, and the locality scenario fails when an unrelated edit leaks
into a brief. The skill text is held by its eval.

## Reuse record

- `Gatehouse.Brief.Change` (`brief/change.ex`): path pattern and
  path-to-context map. Reused.
- `Gatehouse.Brief.gates/3` and `Gatehouse.Planner`: the steps on a
  task's paths. Reused.
- `Gatehouse.Readonly`: the globs. Reused; its private `globs/2`
  becomes public.
- `Gatehouse.Brief.requirements/2`: finds requirements by module names,
  not by id. Not reused for lookup; its spec reader (`specs/1`,
  private today) is, made public beside it.
- `Gatehouse.OpenSpec.Tasks` (`gatehouse_openspec`): the task-line
  reader for the process checks. Not callable from `gatehouse` (D1).
- `openspec show <change> --json --deltas-only`: prints a whole
  change's deltas, not one task's citations, and adds a node process to
  a lane's first step. Not adopted.

## Evidence

MEASURED 2026-11-14 in the Lagrange worktree at `0a76b40c5`, with `wc
-c`: `verify-and-sync-a-products-richer-ash-contract`'s `proposal.md`,
`design.md`, `tasks.md`, `contract.yaml` and `specs/*/spec.md` sum to
34,988 bytes. Task 3.1's line (830), `verification/FR-1219` (1,760)
and design D3 (873) sum to 3,463; task 5.1's line (639),
`verification/FR-1221` (1,371) and design D4 (683) sum to 2,693. In
RESHER `land-1114i`, change 10's five artifact kinds sum to 200,957
bytes for 29 tasks.

## Risks / Trade-offs

- [A task cites too little and the lane misses context] → the
  `Unresolved` section and the escape hatch: a lane may still open a
  file. The planner rule that a task names its requirement and decision
  is already the schema's.
- [Text slicing breaks on an unusual heading] → slicing keys only on
  the headings the schema templates write; a block that cannot be cut
  is listed under `Unresolved`, never printed half.
- [`testing` is over its bytes cap on the base (199,913 of 160,000)]
  → the two requirements add about 4 KB; `split-the-testing-capability`
  D3 moves them to `gates`.

## Migration Plan

None: a new option. The skill paragraph lands with the command.

## Open Questions

- Whether the two requirements are written into `gates` now, which
  needs `split-the-testing-capability` to land first. Pick `testing`,
  moved verbatim by that change's D3; nothing in this design depends on
  the capability's name.
