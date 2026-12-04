## Why

A change's `path:line` citations are checked only for a path that exists and a line inside it (`packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex:17`). When code above a cited line moves, the citation still resolves and now names other code. A coder or reviewer who reads an approved change is sent to the wrong function.

The 2026-11-27 platform review counted about 270 such citations in about 115 open change documents. Each one still resolves, and the code it named has moved since its change was written. Landing `trim-the-narrative-from-hosting` alone moved five of them, in `let-idle-production-apps-sleep` and `audit-the-architecture`. They had to be fixed by hand, as a citation-only edit of approved changes. Every trim or refactor of the packages adds more.

## What Changes

- A new `mix gatehouse.openspec.citations --remap` reads each line citation of an open change's `proposal.md` and `design.md`. For each, it finds the last commit that touched the document and maps the cited lines through `git diff -U0` from that commit to `HEAD`.
  - A citation whose lines sit outside every changed hunk gets its shifted line numbers.
  - A citation whose lines fall inside a changed hunk is printed as needing a reader, and is left as written.
  - `--write` applies the shifts. Without it, the task prints them.
- `mix fix` runs `--remap --write`, so a lane that moves code fixes the citations its diff shifted in the same commit.

## Non-Goals

- Citing by function name in place of line numbers: it would rewrite every open change and add a second citation form.
- Changing what the `citations` check accepts or refuses.
- Archived changes and `openspec/specs/**`.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex` and a new mix task under `packages/gatehouse_openspec/lib/mix/tasks/`.
- `ops/lib/gates.ex`, where `mix fix` gets its mechanical fixes.
- Its test in `packages/gatehouse_openspec/test/`.

## Consumers

- RESHER: its change documents' line citations stay on the code they name after a refactor.
  Cost: none, no call change.
  Escape hatch: do not run `mix fix`.
- Axonn: the same.
  Cost: none.
  Escape hatch: the same.
