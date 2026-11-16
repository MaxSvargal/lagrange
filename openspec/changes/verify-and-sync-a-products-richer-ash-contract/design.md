## Context

`gatehouse_openspec` holds the grader `move-the-ash-contract-verifier-into-the-framework`
ported from Axonn (`ash_verify.ex`, `ash_verify/*.ex`) and the sync of
`verification/FR-074` and `verification/FR-1069` (`ash_sync.ex`). RESHER
wrote a second grader and sync with the same exit codes. This change
adds what that copy grades and renders and the package does not, so
RESHER can delete it. `grade-a-products-process-in-gatehouse-openspec`
adds product keys, the base-ref baseline and the gate mode; nothing of
that is repeated here.

RESHER's code was read for what it grades, never copied. Its keys,
rules and table shape are restated here in the package's own terms.

## Goals / Non-Goals

**Goals:**

- Every key in an open RESHER contract, other than its alias spellings,
  grades in the package.
- Creep sees a change, a removal, a non-goal path and an escape hatch.
- The sidecar is both readable and a baseline a gate can parse.

**Non-Goals:**

- Product keys, the base-ref baseline and the gate mode (approved
  elsewhere).
- RESHER's aliases, its change-from-branch rule and its archived-contract
  baseline (proposal.md, Non-Goals).

## Decisions

### D1. New keys go through the existing claim and fact maps

Each new key becomes a claim in `Claims` keyed by the same derived
criterion id its fact carries in `Facts`, so `Claims.evaluate/2`,
`Creep.measure/4` and the JSON shape stay one path. A transition's id is
`transition:<action>:<from joined by +>`: one action may run from several
`from` sets, and the id must not change when `to` changes, so `to` is a
property. `removed:` on a resource expands to full ids with
`present: false`, which `Claims.met?/3` already grades. Alternative: a
second grading pass for the new keys. It would split the exit grade in
two places, so it is rejected.

### D2. A new fact kind is vocabulary, not creep, until the baseline learns it

`Creep.unlearned_kinds/3` already moves a kind the whole baseline lacks
to `scope_creep_vocabulary`. Axonn's `.baseline.json` files predate
`relationship:`, `transition:`, `state_machine` and `policy:`, so their
first grade reports these there and exits as before. No migration of
old baselines is needed. `policy:<n>` is never creep (spec, FR-1218): a
contract states policies only as `minimum`, and a policy fact would make
every policy edit creep with nothing in the vocabulary to declare it.

### D3. Implicit facts are a behaviour the product lists

`Gatehouse.OpenSpec.AshVerify.Implicit` has one callback,
`implicit(resource :: module(), facts :: map()) :: [String.t()]`, given
the resource's own facts so a module decides from the DSL, not from
names. The grader unions the answers of every listed module and filters
both sides of the delta by them before `Creep` runs. `Implicit.Ash`
covers what Ash adds; a product writes its own for its extensions
(RESHER: tenancy attribute and its `belongs_to`, paper-trail versions
relationship and `<M>.Version`, `archived_at`). The default is `[]`, not
`[Implicit.Ash]`, so Axonn's grade does not change silently.
Alternatives: a list of attribute names in settings (cannot say "the
`belongs_to` source of each relationship"), or reading Spark extensions
for what they add (no extension states that). Both are rejected.

### D4. The coverage registry is the product's; the package calls it

`grade-a-products-process-in-gatehouse-openspec` design keeps "a
coverage registry" a product step because the registry is one product's
bookkeeping. That holds: the package ships no registry, names no file,
and only calls `CoverageRegistry.keys/1` of the module the product
names. What moves is the grading rule (unknown key is exit 3, unreadable
registry is a note), so a key in `contract.yaml` is never content
nothing grades. Alternative: leave `coverage_keys` a product key under
`keys:` of `verification/FR-991`. That reader takes values from a Spark
section, and a registry is not one, so it is rejected.

### D5. One escape-hatch reader for the grader and the sync

`Gatehouse.OpenSpec.AshVerify.EscapeHatches.list/1` returns
`%{at: id, kind: kind}` for each hatch, sorted. `AshSync`'s inline note
(`ash_sync.ex:465-504`) moves onto it, and the escape-hatch table
renders from it. A resource-level change, validation or preparation
counts at each action of the matching type it applies to, so moving one
from an action to the resource keeps the hatch's `at`. Alternative: keep
the sync's private reader and write a second for creep. Two readers
drift, so it is rejected.

### D6. The fact table is the snapshot format

A row is `` | `<criterion id>` | <JSON, sorted keys> | `` with `|`
escaped as `\|`. JSON is written on one line by OTP's `:json` with keys
sorted and `nil` as `null`, as `AshVerify.Output.pretty/1` does in its
pretty form, so the bytes are the same on every checkout and the package
gains no dependency. `parse/1` reads only rows of that shape and skips
headings, prose and the checksum line. The prose above the tables
(actions, steps, policies text) stays for readers. The checksum covers
the text after its own line, so a hand edit is `edited`; a region that
matches its checksum but not the DSL is `stale`. This is the form
`verification/FR-992` reads at the base ref; that task can parse the
sidecars once this lands.

### D7. Changed paths come from git, once per run

`mix gatehouse.openspec.ash_verify` takes `--base REF`; without it, the
merge base of `HEAD` and `main`. The changed paths are `git diff
--name-only <base>` (committed and working tree). `evaluate/5` receives
them in `opts` as it receives scenario verdicts, so the core stays free
of I/O and the glob match is a pure function.

## Risks / Trade-offs

- **Axonn sees new exit 2s.** A modified or removed fact its contract
  does not declare was silently accepted before. That is drift, so the
  stricter grade is the point; its open changes are graded on the next
  run and named in the hand-back of task 8.1.
- **Every sidecar changes once.** The checksum line and tables are new
  text in each `contract.md`. Products regenerate in the same commit that
  takes the pin.
- **A product module answering too much hides creep.** An `implicit`
  answer is a product's statement; a module that answers every id would
  pass anything. The answer is listed under `implicit` in the JSON, so a
  reviewer sees what was left out.

## Open questions

- RESHER's alias spellings (`global: true`, `multitenancy: {global: true}`
  and `{embedded: true}`). Options: (a) RESHER rewrites them in its open
  contracts through its SCR route, to `multitenancy: {strategy: none,
  reason:}` and `data_layer: embedded`; (b) the package accepts them as
  aliases. Pick (a): the package keeps Ash's names, and archived
  contracts are never graded again.
- Whether `Implicit.Ash` is on by default. Pick off (D3), so Axonn's
  grade changes only by FR-1220.
