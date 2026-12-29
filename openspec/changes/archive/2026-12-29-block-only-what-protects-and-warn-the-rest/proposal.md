## Why

Evidence: the design's `## Evidence`. The owner on 2026-12-18 asked to stop refusing work over Cyrillic in specs and docs ("code preferably English only, but do not block") and to move blockers that protect nothing into warnings, autofixes or nothing. The store on 178 over three days held about 90 `refused_start` events on changes that no longer exist, 23 red landings (15 of them only a `tasks.md` conflict), 18 red finish gates on precommit and 201 dropped task gates; `mix gatehouse.report --friction` crashed in a product whose gates module declares no `steps/1`, so nobody saw which check cost what.

## What Changes

- `text: [cyrillic: [code: :warn]]` scopes the Cyrillic check to code paths (`lib/`, `test/`, `config/`, `packages/*/lib`, `packages/*/test`) and makes it a warning; specs, docs, OpenSpec, priv text and commit messages are never judged. Lagrange sets it.
- Commit messages are judged only under `text: [cyrillic: :forbid]`: the message check of land, approve and the land queue, the `commit-msg` hook and the mirror's `pre-receive` (a scoped list there counts as not judged).
- `mix gatehouse.report --friction` no longer crashes on a gates module without `steps/1`, and lists per check its refusals, minutes lost and real catches over 14 days.
- A register classes every refusing check: block, autofix then pass, warn, or remove (`design.md`, "Register").
- A start refused because its change is gone from the base withdraws the change's waiting runs and open items at once, and the watch does not retry it until the change is back.

## Capabilities

### New Capabilities

- `verification`: `FR-9189`, `FR-9190`, `FR-9191`.
- `coding-loop`: `FR-10176`.

## Impact

`packages/gatehouse` (`Gatehouse.Text`, `Gatehouse.MessageCheck`, `Gatehouse.Friction`, `Gatehouse.Report`), `packages/gatehouse_openspec` (approve), `packages/lagrange_loop` (land, runner, refusals), `packages/lagrange_host` (`lagrange-msgcheck-pre-receive`, delivered by a converge of `loop_host` on each mirror host), `.gatehouse.exs`, the docs that said "English only".

## Consumers

- RESHER keeps `text: [cyrillic: :allow]`, which already refuses nothing; it may switch to `[code: :warn]` to see warnings in code.
- A product with `:forbid` keeps every refusal it had.

Cost: warnings in code paths no longer stop a lane; a product that wants refusals keeps `:forbid`.

Escape hatch: set `text: [cyrillic: :forbid]` again.

## Metric

- Refusals per day on 178 (precommit reds, land reds, refused starts) before and after, from the `events` store and the friction report.
