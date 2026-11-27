## Why

Formatting one touched file on an agent host compiles the umbrella's packages. On 2026-11-27 lane wavefin-1127 ran a dev `mix format` on 130 and it compiled `lagrange_loop` (162 files, about a minute at load 8) because the formatter loads path deps as plugins and `import_deps` sources (`~/lanes/wavefin-1127.md`, "Rule slips"). Later `MIX_ENV=test mix format` runs reused the test build but recompiled 3 `lagrange_loop` files and the router of `lagrange_admin_kit` each time. The owner's load rule keeps compiles off 130, so a format of one file broke the rule with no test and no compile asked for.

The root `.formatter.exs` lists `subdirectories: ["packages/*", ...]`, so one format call reads the `.formatter.exs` of every package; `packages/lagrange_admin_kit/.formatter.exs:2-3` names `import_deps: [:phoenix, :ash_phoenix, :backpex, :ash_backpex]` and `plugins: [Phoenix.LiveView.HTMLFormatter]`, and other packages import `:ash`, `:spark` and more. A plugin or imported dep that is not compiled is compiled on the spot. The approved `refuse-a-commit-the-hook-cannot-format` covers the opposite fault (`mix format --no-compile` skipping files); it names no rule for a format that compiles. See design.md, Evidence.

## What Changes

- **A format on an agent host compiles nothing (`verification/FR-1583`).** On a host whose role is agent, the format of a touched file (the plugin's `format-on-edit.sh` and any plain `mix format FILE` an agent runs) SHALL take its plugins and imported deps from a prebuilt build, or, when none is current, SHALL send the file to the check host and write the result back.
- **The compile is a refusal, not a side effect.** With neither a prebuilt build nor a reachable check host the format step exits non-zero with a line naming both, and starts no compile.

## Non-Goals

- The formatter's output and the `inputs:` lists: unchanged.
- The `--no-compile` fallback of the commit hook (`refuse-a-commit-the-hook-cannot-format`): unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1583` (added).

## Metric

- Files compiled by one format of one file on an agent host: 162 plus the admin_kit router on 2026-11-27. Target 0.

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/scripts/format-on-edit.sh`, the lane-gate entry on the check host (a `format` verb).
