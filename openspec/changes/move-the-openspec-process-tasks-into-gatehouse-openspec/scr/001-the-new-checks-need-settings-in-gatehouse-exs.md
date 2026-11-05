# SCR-001: the consumers and change-files checks need two settings an agent may not write

Recommended: accept as a settings edit by the person in `.gatehouse.exs`; behaviour NO.
Covers: openspec/changes/move-the-openspec-process-tasks-into-gatehouse-openspec/tasks.md#1.2, openspec/changes/move-the-openspec-process-tasks-into-gatehouse-openspec/tasks.md#1.4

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

Add to `.gatehouse.exs` under `openspec:`:

```elixir
consumer_roots: ["../axonn-elixir", "../reelsberry", "../resher"],
change_files: [extensions: [".patch", ".ed"], dirs: ["patches", "probe", "check"]]
```

and move `openspec/changes/state-the-public-surface/tag.exs` under that change's `spike/`. Then `change_files()` in `ops/lib/gates.ex` becomes a plain `spec_check("change files", Gatehouse.OpenSpec.ChangeFiles, ...)`.

## Behavior change?

**NO**

Both checks run as written; the setting only names Lagrange's own allowed files and sibling checkouts.

## Blast radius

contained
Capabilities affected: verification

## Alternatives considered

- Add `.patch`, `.sh` and `.pl` to the package defaults. Rejected: `verification/FR-1070` names a one-off script as the thing to refuse, and the defaults serve every product.
