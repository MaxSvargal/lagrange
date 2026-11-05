## Context

A ratchet keeps a number from rising. It does nothing to lower one, and
a report-only ratchet over its row is the same as no ratchet. This
change pays down four such rows and fixes the one tool that turns
headroom into noise.

## Decisions

### D1. `--write` and `--reset` agree on the unit

`SpecBytes.write/1` passes each spec's size rounded up to the next 1000
bytes to `DocRules.lower_bytes/2`, which keeps taking the minimum of the
row and the size it is given. `--write` thus never raises a row and
never lowers one below what `--reset` would write. The agent docs'
`mix docs.rules --write` is unchanged: those rows are deliberately
tight, because every session loads those bytes.

### D2. Fixture ids are named as fixtures

Tests of the OpenSpec tooling build spec trees with made-up ids, which
today land in invented namespaces (`x`, `cap`, `ghost`, `nshop`) and are
counted as debt. A reserved prefix `fixture-` names them as fixtures.
The count skips them only under `test/`, so a fixture id cannot hide in
`lib`. Alternatives: skip every file under `test/` (rejected: a test
that cites a real requirement id it grades must still point at a living
spec); a per-file allow list (rejected: a second ratchet to keep).

### D3. A cited id is adopted, re-cited or dropped

For each unheld id, the task decides in this order:

- **Re-cite** when a living requirement describes the cited code. Most
  `agents/*` ids predate the split of `agents` into `engine` and the
  other capabilities, so the archived changes' history usually names
  the successor.
- **Adopt** when the code holds behaviour no spec states. The task
  writes a draft change with that requirement and cites it.
- **Drop** the citation when the code's behaviour is already stated by
  the requirement of its module.

Each task lowers its namespace's row with
`mix gatehouse.openspec.cited --write`.

### D4. An edge that stays is written down

A compile-connected edge is cut by turning a compile-time reference
(an attribute, a macro argument, a module used in a DSL) into a runtime
one where the DSL allows it. An edge the DSL requires, such as a policy
check module named in a resource's `policies`, stays. Its row is
re-recorded with a comment naming the DSL that forces it.

## Reuse record

- `Gatehouse.OpenSpec.SpecBytes` (`reset/1`, `write/1`, `round_up/1`).
- `Gatehouse.DocRules.lower_bytes/2`.
- `mix gatehouse.openspec.cited` and its `--write`.
- `mix gatehouse.compile_connected` and
  `ops/baselines/compile_connected.tsv`.
- `mix docs.rules` and `docs/agents/bytes.ceiling`.
- `mix gatehouse.openspec.id_next` for adopted ids.

## Enforcement

- `verification/FR-071/S3` and `S4` grade `--write` on a fixture tree.
- `verification/FR-1030/S2` fails the check on a fixture id outside
  `test/`.
- Each pay-down task ends with its row lowered by the tool's `--write`,
  so the ratchet holds the new number.

## Risks / Trade-offs

- **Re-citing 703 `agents` ids is large.** The task is split by
  package, one session each. The row falls with each one, so a stopped
  run still keeps what it paid.

## Open Questions

None.
