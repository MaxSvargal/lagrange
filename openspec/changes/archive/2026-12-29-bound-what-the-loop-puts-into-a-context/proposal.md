## Why

The owner, 2026-12-24 (chat, translated): cut what the loop's commands put into an orchestrator's or an agent's context.

A session pays for every byte a command prints in each later call. Today the brief ignores its own cap once many items wait, `status` prints a megabyte, and `metrics --tokens` prints one line per cost gap (`packages/lagrange_loop/lib/lagrange/loop/tokens.ex:697`).

## Evidence

Measured on the RESHER loop (host 178, platform 23c298a480) on 2026-12-24:

- `mix lagrange.loop brief --orchestrator` returns 232,811 bytes over a cap of 8,192. The 511 waiting rows are 207,738 bytes and the critical section 26,034, because `coding-loop/FR-196` keeps waiting items whole.
- About 65 of about 68 critical rows are `hold-expired:` items of holds written in a change's file; they hide the others.
- `mix lagrange.loop status` returns 1,032,779 bytes in 7,845 lines.
- `mix lagrange.loop metrics --tokens` prints about 80 `cost gap` lines.
- The inbox still lists "cannot be archived" questions of changes archived on main on 2026-12-19 and 2026-12-20.

## What Changes

- **The brief holds its cap (`coding-loop/FR-196`).** Over it, the critical, waiting and plan rows are grouped with a count and the command that lists the rest: by class, or by addressee and kind, the newest first, each one line. An expired hold comes last and shows one row for all.
- **One bound for every command served to a client (`coding-loop/FR-12244`).** `Lagrange.Loop.Bounded` holds one constant, 16,384 bytes, the value `coding-loop/FR-425` gives the inbox. The MCP server passes every answer through it, and `status` prints within it in a shell too. `status --section TITLE` prints one section in full. A shell's `--json` stays complete.
- **The cost gaps are one line (`coding-loop/FR-12245`)** with their count, share and the three largest; `metrics --tokens --gaps` lists them all.
- **A finish item closes with its change (`coding-loop/FR-12246`).** Once the change is archived on main, the pass that withdraws its runs closes its `finish:` items.

## Non-Goals

- Whether an expired hold of a change's file raises an item: `coding-loop/FR-10327` is approved text and says it does. SCR-001 of `give-every-watch-step-and-wait-an-exit` asks for the change.
- The inbox's own listing, `inbox --all` and `inbox show`: `keep-the-inbox-to-decisions` holds them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: modifies `coding-loop/FR-196`; adds `coding-loop/FR-12244` to `coding-loop/FR-12246`.
