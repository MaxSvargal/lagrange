## Context

`mix gatehouse.openspec.ash_verify` turns a contract into claims
(`ash_verify/claims.ex`), reads the DSL into facts (`ash_verify/facts.ex`),
grades each claim against the facts, and reports as creep each fact
neither the contract nor `.baseline.json` names (`ash_verify/creep.ex`).
`verify-and-sync-a-products-richer-ash-contract` (approved, not built)
adds `removed:`, relationships and state machines as claims and facts
(`verification/FR-1217`, `verification/FR-1218`) and an `Implicit`
behaviour whose ids are dropped from creep on every resource
(`verification/FR-1219`). `grade-a-products-process-in-gatehouse-openspec`
grades a product key such as `paper_trail: true` against its Spark
section (`verification/FR-991`).

Nothing ties a member to the key that causes it. The header comment of
RESHER's change 10 contract says that `history: true` adds the
versions, `archived_at`, `archive`, `unarchive` and `restore_version`
and that they are not listed; the grader cannot read a comment, and
SCR-002 of that change lists the members after all.

## Goals / Non-Goals

**Goals:**
- A contract states a resource's shape and its mechanism keys; the
  members a key implies are graded without being written.
- One table per product, read by the grader, so the convention is a
  checked file rather than a header comment.

**Non-Goals:**
- Inferring the table from extensions.
- Changing how a key itself is graded (`verification/FR-991`).

## Decisions

### D1. The table is product data in the contract's vocabulary

`openspec: [ash_verify: [mechanisms: "openspec/mechanisms.yaml"]]` names
one YAML file:

```yaml
version: 1
mechanisms:
  - key: archival
    value: true
    members:
      - {action: {name: archive, type: destroy}}
      - {action: {name: archived, type: read}}
      - {action: {name: unarchive, type: update}}
  - key: paper_trail
    value: true
    members:
      - action:
          name: restore_version
          type: update
          arguments: [{name: version_id, type: uuid, allow_nil?: false}]
        when: {action_type: update}
  - key: contact_info
    value: true
    members:
      - {attribute: {name: contact_info, allow_nil?: false}}
  - key: multitenancy
    value: {strategy: attribute, attribute: tenant_id}
    members:
      - {attribute: {name: tenant_id, type: uuid, allow_nil?: false}}
```

Each member is one entry of a resource's `attributes`, `actions`,
`relationships` or `identities` list, in the keys
`verification/FR-1217` grades, so `Claims` turns it into claims with
the same code as a declared entry. Alternatives: a behaviour module, as
`Implicit` is (D3 there). Rejected for this half: a module answers ids,
not properties, so a missing `version_id` argument could not be graded;
and a reviewer reads a table, not code. A product that needs a
computed rule still has `Implicit` for creep.

### D2. Matching and conditions

A row applies to a resource when the resource declares `key` with a
value equal to `value`, or, for a map, a value holding every pair of
`value`. A resource with `operation: removed` derives nothing. `when:`
takes two forms, both read on the union of the resource's declared
claims and its DSL facts: `{action_type: T}` (some action of type `T`)
and `{key: {K: V}}` (the resource also declares `K` with value `V`).
Any other condition is exit 3. Derived members never feed a condition,
so expansion is one pass and its result does not depend on row order.
Alternative: a fixpoint over derived members. Rejected; no RESHER
mechanism needs it, and one pass is easy to test.

### D3. Precedence

For each resource the grader builds claims in this order: the
contract's own entries, then each applying row's members whose
criterion id the contract neither states nor lists under `removed:`.
A derived claim carries `derived_from: "<key>"`. Graded, it behaves as
a declared claim (missing is exit 1, wrong property is exit 1). Its id
is the same criterion id a declared entry has, so the runner's
repeat-failure fingerprints do not change when a product moves a
member from its contracts into the table. Creep drops each derived id
on that resource, as it drops a declared one.

### D4. Restatement is a note, never a failure

A contract entry whose claims equal the derived ones of an applying
row is listed under `restated` (resource, id, key). It does not change
the exit code: approved contracts are read-only, and RESHER's 542
existing lines must keep grading. A product's draft check may read
`restated` later to keep new contracts short; this change only reports.

### D5. The table is checked like a contract

`Mechanisms.read/2` parses the file with `YamlElixir` (already a
dependency) and checks it before any contract is graded: a missing
file, a row without `key`, `value` or `members`, a member kind outside
D1, a member key outside `verification/FR-1217`'s vocabulary, or an
unknown `when:` form is exit 3 naming the file and the row's index.
A key a row names becomes graded vocabulary at the resource level, so
`contact_info: true` is no longer an ungraded key. When no `readonly:`
glob of `.gatehouse.exs` covers the table's path, the grader prints a
note: an agent that edits the table edits its own grading
(Principle X), and `readonly:` is how a product forbids it
(`verification/FR-1003`).

### D6. Output

Text output adds, per resource, `derived: <id> (<key>)` lines under
the graded claims and a `restated:` section; JSON adds `derived` and
`restated` arrays. `ash_sync` is unchanged: it renders DSL facts, and
derived members are facts like any other.

### Enforcement

The rule "a contract need not list what a key implies" is enforced by
the grader itself: with a table set, an omitted implied member grades
as declared, and a missing one fails the contract exactly as a written
one would. The table's integrity is enforced by D5's exit 3 and by
`readonly:`.

## Reuse record

- `Gatehouse.OpenSpec.AshVerify.Claims` (`claims.ex`): turns resource
  entries into claims. Reused as is for members; no second claim
  builder.
- `Gatehouse.OpenSpec.AshVerify.Implicit` (approved in
  `verify-and-sync-a-products-richer-ash-contract`): unconditional
  non-creep ids. Kept for what holds on every resource; not widened,
  because it answers ids without properties (D1).
- `verification/FR-991` product keys (`grade-a-products-process-in-gatehouse-openspec`):
  grades the key. Not reused for members; a key may be both.
- `Gatehouse.OpenSpec.Contract.parse/1` and `YamlElixir`: parse the
  table.
- `Gatehouse.Readonly` (`packages/gatehouse/lib/gatehouse/readonly.ex`):
  its globs answer D5's note; no new protection mechanism.
- `ash_archival` and `ash_paper_trail` info modules: they could say
  which actions exist, not which a product's wrapper adds under which
  option. Not adopted.

## Evidence

Counted 2026-11-14 in `/Users/maxsvargal/Documents/Projects/resher-wt/land-1114i`
over `openspec/changes/*/contract.yaml` and
`openspec/changes/archive/*/contract.yaml` (115 files, 68,197 lines,
1,454 `- module:` entries):

- Member lines: every line of a list entry whose `name:` is `archive`,
  `archived`, `unarchive`, `restore_version`, `custom_values`,
  `contact_info`, `archived_at` or `attachments`, with its indented
  lines: 542 (480 in the 97 open changes).
- Comment lines naming one of those members: 140.
- `archival: true`: 622; entries named `archive`: 133. 489 resources
  times 7 lines (the shape of SCR-002's replacement) is 3,423.
- `id` with `primary_key?: true`: 1,058; `inserted_at`: 754;
  `updated_at`: 731.
- Axonn (`/Users/maxsvargal/Documents/Projects/axonn-elixir`, open and
  archived contracts): 52 `name: tenant_id` lines beside 286
  `multitenancy` lines.
- SCR evidence: RESHER `openspec/changes/09-load-reference-data-and-currency-rates/scr/004-work-schedule-history-actions.md`
  and `openspec/changes/10-create-company-structure-and-accounting-policy/scr/002-mechanism-members-not-in-contract.md`
  (the latter on the `10-company` lane worktree).

## Risks / Trade-offs

- [A table row hides a member nobody reviewed] → `derived` is printed
  per resource, and the table is one reviewed, read-only file.
- [A product edits the table to silence a failure] → D5's note and
  `readonly:`; the table changes only through a change that names it.
- [A member's properties vary by resource] → the contract states the
  member, which overrides the row (D3).
- [This lands before `verify-and-sync-a-products-richer-ash-contract`]
  → `depends_on` it; relationship members and `removed:` need its keys.

## Migration Plan

Nothing changes until a product sets `mechanisms:`. RESHER writes its
table and keeps its approved contracts; new contracts stop listing
mechanism members. Rollback is unsetting the key.

## Open Questions

- Whether RESHER also moves `history:` (its wrapper option over both
  keys) into the table as a key of its own, or keeps writing
  `paper_trail:` and `archival:`. Either works with D2's
  `{key: ...}` condition; it is RESHER's choice and changes no spec here.
