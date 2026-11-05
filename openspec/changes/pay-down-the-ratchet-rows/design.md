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

### D5. An escape letter is not part of a namespace (decided in 2.1)

`nbilling`, `tbilling`, `nrouting` and `nshop` were not namespaces: the
count read `"\nbilling/FR-009"` in a string literal as `nbilling`. The
check now drops a leading `\n`, `\t` or `\r` escape from a match
before it reads the namespace, so the id is `billing/FR-009`. Renaming
the ids alone could not pay these rows: `\nfixture-billing` would read as
`nfixture-billing`. Graded by the subject
`Gatehouse.OpenSpec.CitedIds.cited/1/escape-letter-is-not-a-namespace`.

### D6. Every fixture id of the tooling tests is a `fixture-*` id (decided in 2.1)

The gatehouse and gatehouse_openspec tests build spec trees with made-up
ids in real-looking namespaces too (`routing`, `studio`, `shop`, `design`,
`kernel`, `platform`, `testing`, `verification`), not only in the
namespaces task 2.1 names. 2.1 renames all of them, with the fixture's
capability directories and arguments, so the rows of 2.3 and 2.4 hold
source citations only. Where the relation of two names is the subject
(`a namespace that prefixes another is not read from it`), the second
name keeps the first as its suffix (`fixture-studio-fixture-design`).
Test comments that told the history of an id were dropped, not renamed.

`cited_ids_test.exs` is the one exception: its tmp tree must cite
unheld ids in `lib/`, where a `fixture-*` id fails. It builds those ids
by interpolation (`#{@agents}/FR-440`), which the count does not read.

`usage-rules.md` showed `cap/FR-001/S1` as an example key; it is a
placeholder, `<cap>/FR-<n>/S<k>`, since a `fixture-*` id outside `test/`
fails the check.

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
