## Why

MEASURED 2026-11-14 on the loop host: `mix lagrange.loop inbox` printed
1.5 MB, which no orchestrator turn can read. Most of it asked no decision:

- 206 `wait` items made 738 KB (median 263 B, max 92,678 B): each names the
  whole transitive `depends_on` chain, re-walked for every path, so a
  diamond of dependencies multiplies it; `steward-the-loop-host` sits under
  more than 20 levels.
- "held by unprioritized" and "waiting on X" items report a state; nobody
  decides them.
- 228 lines of `openspec validate` output, without tabs, leaked in, for
  example the many lines of one change whose schema `lagrange-minimal` is
  unknown: a refused start's reason is the command's whole output.
- 76 asks covered 25 changes: up to 3 runs of one change asked the same
  thing, each listed apart, beside the same-ask alert of
  `coding-loop/FR-286` for the same runs.
- 47 asks about one overflow cause were 47 lines.
- `inbox --json` was silently ignored and printed text.

Metric: inbox bytes on the loop host (1.5 MB on 2026-11-14; target at most
`inbox_max_bytes`, 16 KiB, without `--all`) and items per decision, the
inbox's lines over the distinct decisions they ask (about 3 for the asks on
2026-11-14: 76 over 25 changes; target at most 1.2).

## What Changes

- **The inbox holds decisions; `status` holds the waits
  (`coding-loop/FR-421`).** A waiting change, a hold's effect, a claim and a
  withdrawn ask move to `status` under `Waiting:`. A blocker only a decision
  moves (an ended loop the watch does not restart, a dangling `depends_on`,
  an approved change with nothing open) is one item naming how many waiting
  changes it holds; a draft's approval item says the same.
- **No chain anywhere (`coding-loop/FR-422`):** a blocked change reads
  `blocked by ROOT (+N)` in `status`, the digest and `on_wait`, built
  visiting each change once.
- **One item per change and question (`coding-loop/FR-313`, modified):**
  runs of every task of a change with one ask shape are one item listing
  each task's run; the `coding-loop/FR-286` alert and hold fold into it as a
  note.
- **One item per shared cause (`coding-loop/FR-423`)** across changes,
  expanded by `inbox show ID`.
- **One short line per item (`coding-loop/FR-424`):** ID, change, task,
  question (160 bytes), recommended answer, age and `xN` folded, nothing
  else; a change that fails validation is one item naming the first error.
- **Details on request, JSON and a byte cap (`coding-loop/FR-425`):**
  `inbox show ID` prints the whole item; `inbox --json`; person items
  first, `inbox_max_bytes` default 16384, then `N more`, and `--all`.
- `coding-loop/FR-233` (S4) and `coding-loop/FR-392` are modified to list
  their waits and claims in `status` only.

## Non-Goals

- Answering a cause group with one answer: `notice-a-loop-host-idle-behind-asks`
  adds it. Here grouping changes only the listing.
- Changing what the watch starts or why it waits. Only where and how the
  reasons are printed changes.
- The idle digest (`coding-loop/FR-025`) and `on_wait` input
  (`coding-loop/FR-010`) keep their content, except that a chain reason
  takes the short form of `coding-loop/FR-422` everywhere.
- The status of stale asks (`coding-loop/FR-335`, `coding-loop/FR-336`).

## Risks and decided questions

- **Q0. How much does a line carry?** Decided (owner, 2026-11-14): cut to
  what a decision needs, one line per item by default, details only through
  `inbox show ID`, and no dependency chain anywhere, only `blocked by ROOT
  (+N)` in `status`.

- **Q1. Is 16 KiB the right cap?** Decided by this draft: 16384 bytes is
  about 4,000 tokens, small enough for the orchestrator brief to read the
  inbox every turn beside `status`, and holds about 100 lines of the
  `coding-loop/FR-424` shape (at most about 300 bytes, typically 150),
  four times the 25 changes that asked on 2026-11-14 before folding. It is
  a setting, so a product with more parallel work raises it.
- **Q2. A person's item hidden by the cap.** Person items print first, so
  the cap hides one only when the person's items alone pass 16 KiB; the
  last line still counts them.
- **Q3. A wait that hides a decision.** Waits leave the inbox only when the
  watch itself moves them; the three blocker kinds of `coding-loop/FR-421`
  that only a decision moves stay as items with their count.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-421` to `coding-loop/FR-425`; modifies
  `coding-loop/FR-233`, `coding-loop/FR-313` and `coding-loop/FR-392`
  (renamed).

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Inbox` (`entries/2`, the fold
  and cause keys, the root-blocker items, the cap), `Lagrange.Loop.Watch`
  (the chain reason), `Lagrange.Loop.Status` (`Waiting:` and the claim
  lines), `Lagrange.Loop.Refusals` (the `invalid` item), `Lagrange.Loop.Config`
  (`inbox_max_bytes`) and `Mix.Tasks.Lagrange.Loop` (`inbox --json`,
  `inbox show ID`, `--all`, refused switches).
- The orchestrator skill's loop reference names `status` for waits and
  `inbox show ID` for an item's details.
