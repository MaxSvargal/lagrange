## Context

`Gatehouse.Catches.record/3` runs after every gate and appends one row per step that ran (`catches.ex:23`). A row holds the time, the gate, the step, the status, the seconds and the head sha, and a `warned` or `skipped` row adds its message (`catches.ex:52`). A `failed` row carries no message. The ledger lives under the git common directory and is never committed.

`openspec/promoted.tsv` is the proposal flow's committed ledger today, read by `Gatehouse.OpenSpec.PromotedPointers` and `Gatehouse.Brief` (`brief.ex:292`).

`openspec_check` runs one `Gatehouse.Check` module per rule (`ops/lib/gates.ex:128`), each returning findings over the loaded tree.

## Goals / Non-Goals

**Goals:**
- Every failure leaves a row, without anyone remembering to write it and without touching a tracked file.
- A failure that recurs or costs enough reaches a committed ledger and prints a proposal draft.
- Every accepted lesson ends in a requirement with a check, and a check that misses is flagged.
- A proposal's citations resolve.

**Non-Goals:** the proposal's list.

## Decisions

### D1. Two files, one shape

Both files have six tab-separated columns.

| column | values |
|---|---|
| date | ISO 8601 UTC, to the second |
| signature | D2's form |
| source | `gate`, `ci`, `host`, `review`, `agent-correction` |
| cost_min | a whole number of minutes |
| requirement | a requirement id such as `verification/FR-1016`, or `-` |
| status | `open`, `guarded`, `recurred` |

The journal is `lessons/<key>.tsv` under the user cache directory (`:filename.basedir(:user_cache, "lagrange")`), where `<key>` is a digest of the checkout's git common directory. A checkout's worktrees share it, and nothing tracks it. `_build/lessons/` was rejected because each worktree has its own `_build`, so a failure recurring across lanes would never reach the threshold.

The ledger is `openspec/lessons.tsv`, committed. No row in either file is ever edited. A status change is an appended row. The ledger merges with `merge=union`, which is safe because it only grows.

### D2. A signature is a step and a scrubbed line

A `gate` signature is `<step>: <line>`. The line is the first line of the step's output that reads as an error. Before it is written, each of these is replaced.

- The value of any environment variable six characters or longer becomes `$NAME`.
- A token matching a secret shape becomes `<secret>`. The shapes are key prefixes, JWTs, and long base64 or hex.
- A sha, a number, a temporary path and a port become `<sha>`, `<n>`, `<tmp>` and `<port>`.
- A path under the checkout becomes relative. A path under `deps/lagrange` stays as `deps/lagrange/...`.

The line is cut at 160 characters, and tabs become spaces. A `host` signature is `deploy: <outcome> <unit>` or `deploy-health: <finding kind>`.

The same step failing again on the same head adds no journal row. A rerun of an unchanged failure is not a new occurrence.

### D3. Writers

- `Gatehouse.Lessons.record/3` runs beside `Catches.record/3` in `Gatehouse.Gates` and appends each `failed` result to the journal. The gate result's message is extended to keep the step's first error line. `cost_min` is the step's seconds, rounded up to a minute.
- `mix host.deploy` appends one `host` journal row when it ends `degraded`, `failed`, or with a `deployment/FR-223` finding. `cost_min` is the deploy's wall time.
- `mix lagrange.lessons add SIGNATURE --source review|agent-correction|ci --cost MIN` appends one row to the ledger directly, scrubbed as in D2. A person who stops to record a correction has already judged it worth keeping.

### D4. Promotion and drafts

`mix lagrange.lessons` groups the journal by signature. A signature with 3 or more journal rows, or 30 or more minutes in all, that the ledger does not hold yet, is promoted. Its journal rows are appended to the ledger, `open`. A journal signature whose last ledger row reads `guarded` is promoted on its first row, written `recurred`. The task then prints one line per ledger signature, with the count, the total cost, the status, the requirement and `platform` when the signature names `deps/lagrange`. `recurred` signatures print first.

For each `open` ledger signature with no requirement id, the task prints a draft, up to `LAGRANGE_LESSONS_DRAFTS` a week (default 2). A draft holds a proposal's headings. Its Why lists the rows with their dates and sources, and its What Changes asks for a requirement and its check. Once the cap is reached, each further signature gets one line and no draft. The week's drafts are recorded beside the journal, and a signature drafted that week does not count again.

The task writes the ledger and nothing else in the tree. It never writes a change and never commits.

### D5. The guard a change declares

An accepted lesson becomes a requirement in the change's spec delta. The change's `contract.yaml` lists `lessons:` entries, each with a `signature:`, a `requirement:` and a `check:`. A check is one of these.

- A gate step name the repository's gates list.
- A test path under the change's own contract rows.
- A `mix` task the tree defines.

`Gatehouse.OpenSpec.Lessons` fails an entry whose signature has no ledger row, whose requirement is not in the change's spec delta, or whose check is none of the three or names a `.md` file. It also fails a `guarded` ledger row whose requirement id is in no spec and no open change. Archiving appends one `guarded` row per entry, with its requirement id.

### D6. Citations resolve

`Gatehouse.OpenSpec.Citations` reads `proposal.md` and `design.md` of each change created on or after this change's archive date. A backticked `path:line` or `path:line` to `:line` is a citation. A path resolves as written from the root, or by a basename that only one tracked file has. A citation fails when the file is missing, the basename is ambiguous, or the line is past the file's end.

A citation to another repository is written `<repo>@<sha>:<path>:<line>` and is not resolved. Command output goes in a fenced block under the design's `## Evidence`, its first line `$ <command>`. A Why with no citation, no cross-repository citation and no reference to the Evidence section fails.

## Enforcement

- `verification/FR-1013` and `FR-1014`: `Gatehouse.Lessons` on every gate, `mix host.deploy` on every deploy, and their tests.
- `verification/FR-1015`: `mix lagrange.lessons` and its test.
- `verification/FR-1016`: `Gatehouse.OpenSpec.Lessons` in `openspec_check`, and the archive step.
- `verification/FR-1017`: `mix lagrange.lessons` run in a product fixture.
- `verification/FR-1018`: `Gatehouse.OpenSpec.Citations` in `openspec_check`.

## Reuse record

- `Gatehouse.Catches` and its call site in `Gatehouse.Gates` give D3 its hook and its results. Lessons is a second consumer of the same results, not a second recorder.
- `openspec/promoted.tsv` sets the ledger's place and form, a committed TSV the proposal flow reads.
- Git's built-in `union` merge gives the ledger its merge. No driver is added, since the `bookkeeping` driver's kinds key rows the ledger does not need keyed.
- `Gatehouse.OpenSpec.Tree` and the `Gatehouse.Check` behaviour give D5 and D6 their input and their findings.

## Risks / Trade-offs

- The journal is per machine. A failure seen only on CI or in a cloud session reaches the ledger through `mix lagrange.lessons add`, not by itself.
- D2's scrub is a deny list. A secret of a shape it does not know could reach a journal row, and from there the ledger. The scrub runs before the write, and a test feeds it each known shape. The environment rule also catches any secret the gate's environment holds.
- A signature tied to error text splits when the text changes. Grouping by step alone was rejected, because unrelated failures of one step would merge.
- `merge=union` keeps both sides' rows, including a row both branches promoted. Grouping counts a row once by its date and signature.

## Migration Plan

D1 to D3 ship first, with an empty `openspec/lessons.tsv` committed in Lagrange. D4 follows once the journal has rows. D5 and D6 ship together into `openspec_check`, each exempting the changes created before it.

## Open Questions

- Whether `ci` rows should append from the CI job itself. Today only `mix lagrange.lessons add` writes them.
