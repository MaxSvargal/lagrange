## Context

Principle X keeps the person on the specs and the agents on the code. What
the person still owes has lived in the orchestrator's chat: a hand-kept list
of drafts to approve, SCRs to answer, protected edits, external actions,
ownerless capabilities and debt dates. That list goes stale the moment a
lane lands, and each item reads differently. This change derives the list
from the repository, gives every item the same shape, and writes the
anchors the orchestrator's last list was missing, so the next list is a
command's output and not a recollection.

## Goals / Non-Goals

**Goals:** one command, `mix gatehouse.openspec.person [--json] [--within
N]`, that lists what belongs to the person with an id, type, anchor,
reason, recommendation, command and due date; every item the orchestrator
named on 2026-11-05 shows with a recommendation.

**Non-Goals:** acting on an item (the command only prints); changing the
approve escalation, its task or any protected path; the loop inbox itself.

## Decisions

### D1 - Six sources, six types

| Type | Source |
|---|---|
| `approve` | a draft whose `Escalation.reasons/3` is not empty |
| `scr` | a file under `changes/*/scr/` with no decision line |
| `protected-edit` | a waiting patch, or an attended task naming a protected path |
| `external-action` | any other attended task |
| `ownership` | a namespace `CitedIds.unheld/1` returns |
| `deadline` | a `debt: true` ratchet file with rows ending within the window |

The approve source calls `Gatehouse.OpenSpec.Escalation.reasons/3`, the
same function `mix gatehouse.openspec.approve` refuses on, so the queue and
the refusal cannot disagree. Neither file is edited.

Alternative: one source per hand-kept list. Rejected: the list is what goes
stale.

### D2 - The id is a hash of type and anchor

The id is the first eight hex digits of SHA-256 over `type <> "\n" <>
anchor`. It holds across runs and machines while the anchor stays, and it
changes when the item moves, which is the moment a person should look
again. Eight digits leave a collision chance near 1 in 4 billion per pair,
far below the few dozen items a repository holds.

Alternative: a counter. Rejected: it shifts whenever an earlier item
closes.

### D3 - An SCR closes on a decision line

An SCR drops out once it holds `Decision: <text>` or a `Status:` line whose
value starts with `accepted`, `rejected`, `withdrawn`, `superseded` or
`applied`; the existing SCRs already close with the second form. The
command appends `Decision: accepted as recommended, <date>` when the SCR
states `Recommended:`, so accepting the orchestrator's pick is one line;
any other answer opens the file in `$EDITOR`. `Due:` gives the date and
`Covers: <anchor>` folds other items into the SCR (D4).

### D4 - Tasks, patches and Covers

A task is the person's when its text starts with `(attended`, `Attended` or
`{person:`, or when its heading says `(attended)`. Its recommendation and
command are the `Recommended:` and `Command:` lines indented under it; the
command is never guessed from backticks in the text, because a task often
names a command another repository runs. A task that names a listed SCR or
patch by file name is that item already and is not listed twice.

A `.patch` or `.diff` at a change folder's top or under `patches/` is a
`protected-edit` until `git apply --reverse --check` accepts it, so
applying it closes the item with no bookkeeping. Its preamble (the lines
before the first `diff`) carries `Recommended:` and `Covers:`.

`Covers:` lets one decision close several anchors: the settings patch
covers the two tasks that each asked for part of it.
The covering item takes the covered items' type when they share one, the
earliest due date, and lists their ids, so a person who knew the old id
finds it.

### D5 - Ownership and deadlines reuse the existing data

Ownership reads `CitedIds.unheld/1`, the data `mix gatehouse.openspec.cited`
prints, one item per namespace. Deadlines read the `bookkeeping:` ratchets
through `Gatehouse.Bookkeeping.settings/1`, keep the `debt: true` files, and
count rows whose `# owner: X until: D` date falls within the window.

The window is 90 days, not 30. On 2026-11-05 the 1374 debt rows end
2027-01-18 to 2027-02-03, 74 days out: a 30-day window hides the cliff
until 2026-12-19, when paying it down no longer fits. `--within 30` gives
the narrow view.

### D6 - The loop inbox reads the same JSON

`--json` prints `{"items": [...]}` with the eight keys of FR-1065. The loop
inbox of `drive-a-loop-from-a-chat-within-limits` SHALL read this output,
not a second derivation, when that change reaches its inbox task; that
change owns the wiring. The keys are additive: a consumer ignores keys it
does not know.

### D7 - The anchors, and how the orchestrator presents the list

Running the command on `main` showed items with no recommendation and
named items with no anchor. Written in this change, outside protected paths:

- `Recommended:` lines in the seven open SCRs; where an SCR offered options
  without a pick, the pick is the orchestrator's: let-a-product-rule
  SCR-002 option A, specify-the-core SCR-002 option B, SCR-003 option B.
- SCRs: the Cyrillic examples in two specs (translate), the testing spec
  over its byte ceiling (split, never raise), four capabilities cited with
  no requirements and the 13 `design/` ids (remove the citations), engine
  FR-562 (narrow the text to the code), platform FR-101 (the later of the
  30-day git age and `Removed-after:`), the unpriced model (keep the
  catalog maximum, hold-model D2), hosting staying in Lagrange (due
  2027-02-05, D7 of split-the-core).
- The draft `split-the-gates-out-of-the-testing-capability`, which the
  testing SCR names.
- A `Recommended:` preamble on the commit-msg patch, and this change's
  `patches/gatehouse-exs.patch`: one settings edit, generated against
  `main`, with the `readonly:` list of let-an-agent-rewrite D4 (holding
  keep-repository 4.2's entry once), the `tick_requires:` of its D5, and
  the two Russian `text: [allow:]` entries removed (ship-russian 3.1). The
  text step fails on the Russian catalogues until they are deleted, so the
  patch goes in the commit that deletes them. validate-the-platforms-prompts
  2.5 is not in it: Lagrange lists its precommit steps in `Ops.Gates`, so
  that task is reworded as code work.
- `Recommended:` notes under the external tasks: ash_oban, Igniter,
  tell-a-caller 2.2, ship-russian 2.1 and 2.2.

The orchestrator presents the list as the text output does: grouped by
type in D1's order, each item with its recommendation first, then the
reason, then one command. It does not paraphrase an item or merge two; a
person answers by running the command or by naming the id and a different
choice. This rule lives here, not in `docs/agents/`, because every file
there is at its `docs.rules` byte ceiling.

## Reuse

| Need | Reused | Not written |
|---|---|---|
| refused drafts | `Escalation.reasons/3` | a second escalation rule |
| change folders, tasks | `Tree.load/2`, `Metadata.text/2` | a tasks parser for change discovery |
| unowned ids | `CitedIds.unheld/1` | a citation scan |
| debt files | `Gatehouse.Bookkeeping.settings/1` | a ratchet reader |
| JSON | Elixir's `JSON` | a dependency |

## Enforcement

`test/gatehouse/open_spec/person_queue_test.exs` grades FR-1065 to FR-1068;
the fault injections in tasks 1.1 and 1.2 show an SCR that keeps its
decision, a refused draft that drops out, a ticked task that lists, and a
protected task read as external each fail a named test.

## Risks / Trade-offs

- [A task marked by prose the markers miss stays off the list] - the
  markers are the ones the open changes use; a new form is a one-regex
  change.
- [`Covers:` names an anchor that no longer exists] - the covering item
  lists with no `covers`, so nothing is lost.
- [Ownership items for routing, sandbox and studio carry no
  recommendation] - they were not in the orchestrator's list; the next run
  shows them, and the person or a lane writes the SCR.

## Open Questions

None.
