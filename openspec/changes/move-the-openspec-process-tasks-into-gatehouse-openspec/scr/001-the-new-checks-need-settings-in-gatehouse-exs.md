# SCR-001: the consumers and change-files checks need two settings an agent may not write

Recommended: accept the revised replacement: the person applies `patches/scr-001-settings.patch` to `.gatehouse.exs`; a relative consumer root resolves against the main checkout, and a root not on disk is reported `not checked: <root>`; behaviour NO.
Covers: openspec/changes/move-the-openspec-process-tasks-into-gatehouse-openspec/tasks.md#1.2, openspec/changes/move-the-openspec-process-tasks-into-gatehouse-openspec/tasks.md#1.4

Status: decided
Decision: accepted as revised (orchestrator under standing permission 1, 2026-11-06); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: tasks 1.2 and 1.4 of this change; `.gatehouse.exs` is read-only to agents

## Current text

> Add `ChangeFiles` to the check list and the Lagrange gate list; verify `mix gatehouse.openspec.check` passes over Lagrange's open changes.

## Why the loop cannot satisfy it

Run over Lagrange's open changes, `Gatehouse.OpenSpec.ChangeFiles` names ten files that other changes keep on purpose: patches a person applies (`patches/*.patch`, `principle-x*.patch`, `archived-agents-spec.ed`), probe scripts (`probe/*.sh`), a back-translation check (`check/back-translate.pl`) and `state-the-public-surface/tag.exs`. The extensions and dirs that admit them are a product setting, and `.gatehouse.exs` is read-only to agents. Until the setting lands the Lagrange gate step `change files` reports and does not block.

`Gatehouse.OpenSpec.Consumers` checks a platform draft's first consumer path under the root and each `consumer_roots:` entry. Lagrange's drafts name Axonn, Reelsberry and RESHER paths, which with no `consumer_roots:` setting fail rather than report as unchecked.

## Fault layer

Settings

## Proposed replacement

Revised 2026-11-06. The first text proposed `consumer_roots: ["../axonn-elixir", ...]` resolved against the checkout's root. Lanes live in their own directory, where `../axonn-elixir` does not exist, so the check would pass or fail by where the checkout sits: the same fault SCR-003 rejects.

The revision has three parts, in code, settings and files:

1. `Gatehouse.OpenSpec.Consumers` resolves a relative consumer root against the main checkout of the repository. When the root's `.git` is a file naming a gitdir with a `commondir`, that is the common dir's parent; otherwise it is the root itself. Every linked worktree, wherever it sits, therefore looks where the main checkout looks. A root that is still not on disk, as on a CI runner with no sibling checkouts, is reported `<change>: not checked: <root>; ...` as advisory and neither passes nor fails. Only a path missing while every root is on disk fails. The change's delta of `verification/FR-058` says so, and `consumers_test.exs` grades it with a lane created by `git worktree add`.
2. The person applies `patches/scr-001-settings.patch`. It appends `consumer_roots: ["../axonn-elixir", "../reelsberry", "../resher"]` and `change_files: [extensions: [".patch", ".ed"], dirs: ["patches", "probe", "check"]]` after `proposed_contract:` under `openspec:`, so it does not touch the `bytes:` line.
3. `openspec/changes/state-the-public-surface/tag.exs` moves to that change's `spike/tag.exs`. `ops/lib/gates.ex` runs `change files` as a plain `spec_check` that blocks.

## Behavior change?

**NO**

Both checks run as written. The settings only name Lagrange's own allowed files and sibling checkouts. The root resolution makes a lane's verdict match the main checkout's.

## Blast radius

contained
Capabilities affected: verification

## Alternatives considered

- Add `.patch`, `.sh` and `.pl` to the package defaults. Rejected: `verification/FR-1070` names a one-off script as the thing to refuse, and the defaults serve every product.
- Take the roots from an environment variable with a documented default, and have CI name them. Rejected: the default would still resolve against the checkout's root, and a variable each runner must set is one more thing to forget. Resolving against the main checkout needs no setup, and CI, which has no siblings, gets `not checked:`.

## Decision

Decided 2026-11-06: accepted in principle by the orchestrator under the owner's standing permission 1 (behaviour-neutral), on condition that the result not depend on where the checkout sits. Revised as above. The code, the `tag.exs` move and the `gates.ex` step are committed on `lane/axonn-tools`. The orchestrator applies `patches/scr-001-settings.patch` to `.gatehouse.exs`. Until then, `change files` fails on the ten files above.
