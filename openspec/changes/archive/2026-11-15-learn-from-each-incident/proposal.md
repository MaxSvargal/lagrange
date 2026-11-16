## Why

Nothing in the repository counts how often a failure recurs or what it costs, so nothing says when one has earned a change. The incidents of 2026-11-04 and 11-05 are the case in point.

The repository already records every gate step it runs. `Gatehouse.Catches` appends one row per step to `gatehouse/ledger.tsv` under the git common directory (`catches.ex:4`), from `Gatehouse.Gates` after each gate (`gates.ex:416`). That ledger is uncommitted, holds no error text for a failed step (`catches.ex:52` to `:56`), and keeps every passing row too. It cannot say which failure keeps coming back. Deploy outcomes and review corrections are recorded nowhere.

Proposals carry the same risk in their facts. Two overstated claims needed a correction commit, and no check reads whether a citation in a proposal resolves.

## What Changes

- **Failures land in a local journal.** A failed gate step appends a row to an uncommitted journal in the user cache directory, shared by a checkout's worktrees. Its signature is the step and its first error line, normalized, with no environment value or secret in it. A `mix host.deploy` that ends `degraded`, `failed` or with a health finding (`deployment/FR-223`) appends a row there too. No tracked file changes when a gate fails.
- **A lesson is promoted only when it has earned it.** `openspec/lessons.tsv` is committed beside `openspec/promoted.tsv`, because its reader is the proposal flow. Each row has the date, a signature, the source, the cost in minutes, a requirement id and a status. The sources are `gate`, `ci`, `host`, `review` and `agent-correction`. The statuses are `open`, `guarded` and `recurred`. `mix lagrange.lessons` promotes a journal signature seen 3 or more times, or costing 30 minutes or more in all. `mix lagrange.lessons add` writes a review or agent correction there directly. The file is append-only and merges with `merge=union`.
- **A promoted lesson prints a draft.** For an `open` signature with no requirement id, `mix lagrange.lessons` prints a draft OpenSpec proposal whose Why cites the rows. It never writes a change or commits anything, and it prints at most two drafts a week.
- **A lesson ends in a requirement with a check.** An accepted lesson's rule goes into a spec as a requirement whose check is a lint, a test, a gate step or a generator, never a Markdown file. The change names the signature, the requirement and the check in its `contract.yaml`. Archiving it appends a `guarded` row with the requirement id. A guarded signature that fails again is promoted at once as `recurred` and listed first, because the check missed it.
- **Products keep their own ledger.** The same task runs on a product's journal and its `openspec/lessons.tsv`. A signature whose file lies under `deps/lagrange` is reported as a platform lesson.
- **A proposal's citations resolve.** Each `path:line` citation in a new change's proposal and design must name a file in the tree and a line it has. A Why that cites nothing fails.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: the journal, promotion, drafts, the guard a change declares, and proposal citations.

This change adds to `verification` while `specify-the-core-before-more-tooling` proposes to freeze it. The reason is that this is the loop that decides which tooling earns a change, so it narrows later additions rather than adding to them.

## Impact

- `gatehouse`: `Gatehouse.Lessons` (new) for the journal's rows, normalization and grouping, called beside `Gatehouse.Catches.record/3`.
- `gatehouse_openspec`: two checks, `Gatehouse.OpenSpec.Lessons` and `Gatehouse.OpenSpec.Citations`, listed under `openspec_check` in `ops/lib/gates.ex`.
- `lagrange_gen`: `mix lagrange.lessons`, beside `mix lagrange.upgrade`.
- `lagrange_host`: `mix host.deploy` appends its outcome to the journal.
- `.gitattributes`: `openspec/lessons.tsv merge=union`.

## Non-Goals

- Committing a row per failure. The journal stays local, so a failed precommit is never commit churn or a merge conflict.
- Keeping the ledger under `openspec/specs/`. Specs are the normative contract, held by byte ceilings and the obligations lock. The ledger is evidence, and a rule it earns becomes a requirement in a spec.
- Agent chat reports. No gate reads a chat, so their citations stay a matter of the agent's instructions.
- Checking what a cited line says. The check proves a citation resolves, not that it supports the claim.
- Writing a proposal's text with a model. The draft is a template filled with rows.
- Applying or committing a draft.
- Replacing the catch ledger. It stays the raw record of every step run.

## Later

- Aggregating ledgers across repositories, so a platform lesson seen in two products counts once at the platform.
- A model-written draft Why from the rows.
- Reading the cost of a gate row from the catch ledger, as the minutes to the step's next pass.

## Assumptions

- A first error line normalized as D2 describes stays stable across runs of the same failure. A failure whose text changes counts as a new signature.
- A repository opts in by committing `openspec/lessons.tsv`. Without the file, no writer appends anything.
- Existing open changes predate the citation rule and are exempt by their `created` date.

## Consumers

- Axonn and Reelsberry commit their own `openspec/lessons.tsv` and run `mix lagrange.lessons` through their pin.

Cost: one module, two checks, one task, one committed file per repository.
Escape hatch: deleting `openspec/lessons.tsv` stops every writer. `LAGRANGE_LESSONS_DRAFTS` sets the weekly cap.
