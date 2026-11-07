## Context

MEASURED 2026-11-05 (`remove-the-places-agents-get-stuck`, design): of
the ten largest losses in four days of lanes, two (format failures,
part of id collisions) show in the catch ledger; the other eight were
found only by reading transcripts. The catch ledger has a fixed column
set governed by `verification/FR-078`, and `Gatehouse.Report` parses
its first five columns.

## Decisions

### D1. A sibling file, not new ledger rows

Refusals go to `friction.tsv` beside `ledger.tsv`: time, source
(`commit-msg`, `pre-commit`, `approve`, `status`, `ids`,
`plugin:precommit`, `plugin:stop`), key, branch, head, fix line.
`Gatehouse.Friction.record/3` writes it from Elixir; shell hooks append
with one `printf` line through a shipped helper,
`priv/githooks/friction-record`, so a hook starts no VM. A failed write
is ignored by a hook and printed by Elixir; it never changes a result.

Alternative: rows in `ledger.tsv` with a new gate name (rejected:
`Gatehouse.Report` would count refusals as gate catches, and FR-078's
outcome set has no place for them).

### D2. Keys, not messages

The key is the refusal's row in `remove-the-places-agents-get-stuck`'s
`priv/refusal_fixes.tsv` when that lands, and the refusing module and
function until then. A refusal's text can quote a commit message or a
command; the ledger keeps neither.

### D3. One report, a second mode

`mix gatehouse.report --friction [--since DAYS] [--transcripts DIR]`
reads `friction.tsv` and the `failed` rows of `ledger.tsv` (key
`<gate>/<step>`) in the window, default 7 days, and prints per key:
count, distinct branches, repeats (the same key on the same head, which
means a retry with nothing changed), fix line. Sorted by count, then
repeats.

`--transcripts DIR` reads the `*.jsonl` files under DIR and counts tool
results marked as errors whose text matches a row of a fixed pattern
table (`priv/harness_refusals.tsv`: key, pattern, fix), for example a
refused edit of a file not read, a blocked `sleep`, a command moved to
the background by a timeout, a hook denial by hook name. Only counts
and keys leave the reader. The table is the one
`read-a-loops-sessions-and-report` names denials by, when that lands;
until then this change ships it.

### D4. The orchestrator reads it

`lagrange-orchestrator` runs `mix gatehouse.report --friction` when an
orchestration starts and names the top five causes in its plan, with a
lane for any cause that has grown since the last report.

## Reuse record

- `Gatehouse.Catches.path/1`: the directory; `friction.tsv` is its
  sibling.
- `Gatehouse.Report.rows/1` and its window handling: reused for the
  `failed` rows.
- `mix gatehouse.report`: gains a mode, no new task.
- Considered: a `PostToolUse` hook that logs harness refusals as they
  happen (rejected: harness refusals do not all reach a hook, and the
  session files already hold them).

## Enforcement

`verification/FR-1106/S1` to `S3` and `verification/FR-1107/S1` to `S3`
in `gatehouse`'s suite over fixture ledgers and fixture transcripts
written by the tests.

## Risks / Trade-offs

- **Transcript format belongs to the harness.** A pattern that stops
  matching counts zero; the report prints each pattern's count, so a
  zero next to a known cause is visible.
- **The ledger grows.** About 300 rows a week at the measured rate;
  the same retention as `ledger.tsv`.

## Open Questions

None.
