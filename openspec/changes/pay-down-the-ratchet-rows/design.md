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

### D7. Most `agents` ids need their requirement adopted (decided in 2.2)

The 128 `agents` ids cited in Lagrange come from axonn's `agents*`
specs. No Lagrange requirement has the same title as any of them. A
re-cite was made only where a living requirement's text states what the
cited line does:

- `agents/FR-542` -> `engine/FR-435` on the four `Run` fragments
  (`lease.ex`, `lifecycle.ex`, `reads.ex`, `spend.ex`): the run holds
  only the engine's state.
- `agents/FR-429` -> `engine/FR-428` in `grants.ex` and
  `stage_tools.ex`: the tool ceilings a stage receives come from its
  role's declaration.
- `agents/FR-440` -> `engine/FR-450` on the `packages compile alone`
  gate step, which compiles `lagrange_engine` alone (the generated
  table in `docs/agents/gates.md` changes with it, byte for byte).

Dropped, because a requirement on the same line already names the
behaviour: `agents/FR-277` in `AgentsLive.Provenance`
(`admin-console/FR-024`), and `agents/FR-250` in `RunScreensTest`
(`admin-console/FR-010`, `FR-011`). `agents/FR-272` named a planner
switch axonn retired, so a comment on its leftover event kind keeps the
history without the id.

Partial matches were not re-cited. `metering/FR-034` and `FR-037`
state the reservation and the lift, but not the budget a run gets
(`agents/FR-424`), the park (`FR-425`) or who may lift (`FR-426`).
`engine/FR-436` names the stage's reply, plan and self-check as
artifacts, but not the durable types of `agents/FR-439`.
`engine/FR-454` and `FR-455` decide and read an ask, but not its
declaration (`agents/FR-453`). `agents/FR-490` is a different rule
from `agents/FR-354`. Re-citing these would pass the count and leave
the code's real rule unstated.

The other 689 citations need their requirements adopted, under the
same ids, as `adopt-the-hosting-requirements` and
`declare-deliverables-with-spark` did. The adoption is drafted outside
this change. Ids marked `*` are also cited by a living Lagrange spec, so
that spec points at a rule Lagrange does not state. Counts are
citations. Ids are `agents/FR-<n>`, grouped by the axonn spec holding
them:

- `agents` (59): 275* (16), 276 (5), 277* (4), 278* (11), 288 (3), 295 (2), 296 (1), 297 (1), 305 (1), 430 (1), 431 (14)
- `agents-briefing` (1): 285 (1)
- `agents-flows` (307): 392 (22), 393 (10), 394 (8), 395 (13), 396 (8), 397 (10), 398 (8), 400 (12), 406 (4), 407 (2), 408 (3), 409 (5), 410 (4), 411 (4), 413 (1), 415 (6), 416 (3), 417 (3), 418 (3), 439 (7), 453 (5), 460 (5), 461 (18), 462 (4), 463 (7), 464 (17), 465 (6), 466 (4), 467 (3), 468 (14), 469 (4), 473 (7), 474 (3), 476 (13), 477 (3), 478 (9), 479 (7), 480* (7), 493 (2), 494 (4), 543 (24), 544 (5)
- `agents-records` (107): 237 (2), 248 (1), 249 (1), 263* (1), 282 (9), 283 (12), 284 (8), 289 (9), 290* (9), 291* (18), 292* (7), 420 (8), 421 (9), 422 (6), 423 (7)
- `agents-roles` (100): 097 (1), 232 (2), 260 (2), 268* (7), 279 (12), 280* (13), 281 (9), 293 (5), 294* (9), 307 (1), 310 (2), 313 (1), 315 (4), 316 (1), 318 (7), 319 (1), 323 (3), 324 (1), 325 (2), 331 (1), 332 (1), 334 (1), 354 (6), 377 (7), 412 (1)
- `agents-runs` (92): 003 (1), 090 (4), 091 (3), 092 (2), 229 (1), 243 (2), 244 (2), 255 (1), 262 (2), 265* (4), 335 (10), 336 (2), 379 (1), 424* (11), 425* (4), 426 (4), 443 (6), 444 (3), 482 (7), 483 (3), 484 (3), 540 (11), 541 (2), 546 (3)
- `agents-transcript` (23): 264* (7), 308 (4), 432 (4), 433 (3), 434 (5)

`agents/FR-434` lives in axonn's `agents-transcript` inside an
unnumbered requirement (the run's event counter is its own row). Its
adoption needs a heading of its own. `agents/FR-318` is also cited by
the product-free `packages/gatehouse` (`outside_calls.ex`). Once
adopted, that id still names a Lagrange rule inside a tool meant for
any product.

### D8. The small rows wait for adoption too (decided in 2.4)

`agents-runs` is not a namespace. `terminal_cause_test.exs` wrote three
axonn ids under the name of the spec file that holds them. They now read
`agents/FR-090`, `FR-091` and `FR-095`. The `agents-runs` row falls from
3 to 0, and the `agents` row rises from 689 to 692 by the same
citations. The total does not change.

No other id of these rows has a living Lagrange requirement that states
its line, so none is re-cited or dropped:

- `deployment` (40): `FR-032`, `FR-035`, `FR-041`, `FR-042`, `FR-044`,
  `FR-074`, `FR-079`, `FR-080`, `FR-081`, `FR-087` and `FR-088`. Axonn
  wrote them in `add-a-second-sandbox-host`,
  `operate-the-platform-from-one-command` and earlier host changes. It
  removed each delta from its archive with "Lagrange takes them at its
  next spec change". Their text is in axonn's git history. They are
  Lagrange's to adopt, in `deployment`, under the same ids.
  `deployment/FR-091` states that the per-host gateway holds no platform
  secret. It does not state the gateway host's role (`FR-032`).
- `assets/FR-020` (7): the staff library. Axonn's
  `share-a-staff-library` left it unsynced, and Lagrange's `assets/FR-009`
  covers only template-linked assets. Adopt it in `assets`.
- `testing/FR-086` (2): a run's own object-store bucket in
  `lagrange_test_kit`. No spec holds it. Adopt it in `testing`.
- `api` (8): `FR-002`, `FR-003`, `FR-005` and `FR-008` are axonn's `api`
  spec (token grants, Idempotency-Key, answering a gate, the request
  bound). Lagrange code implements them in the engine, kernel and
  resource packages. `accounts/FR-038` covers only the token's secret.
  Adopt the four in a Lagrange `api` capability, or move the code that
  implements them into the product.
- `design` (15): thirteen axonn product requirements (`design-capture`,
  `design-research`, `design-materialization`, `design-gallery`,
  `design-catalog`). They are cited from framework packages
  (`lagrange_storage`, `lagrange_site`, `lagrange_browser`,
  `lagrange_kernel` migrations, `lagrange_payments`, `lagrange_web_kit`
  and `lagrange_gen` tests). A framework package should not cite a
  product's rule. Each case either states the framework rule it relies on
  as a Lagrange requirement, or is cut with `split-the-core-from-the-agent-studio`.

### D9. A kept edge is debt under the shared owner (decided in 3.1 and 5.1)

Task 3.1 cut two kernel and gen edges and kept six that the Ash DSL
forces: five resources whose `policies` name `Checks.ProductAllows`, and
`Outbox -> Outbox.SignalReceipt` from the domain's `resources`. Merging
main brought the `BoundSession` resource with two more of the same
kinds, and main's rule that every `compile_connected.tsv` row is debt
with `# owner: <handle> until: <date>`. The eight rows take the tail the
existing rows carry (`@maxsvargal`, 2027-01-27), and a comment names the
DSL that forces them. A DSL-forced row cannot be paid by a code change
in the package. When its date comes, the owner either re-dates it or the
debt check learns a row class for edges a DSL requires. That choice is
left to the owner of `give-every-ratchet-an-owner-and-an-end`.

### D10. A facade is named, not referenced (decided in 3.2)

`@moduledoc tier: :internal, facade: LagrangeWeb.Router` is
evaluated in the module body, so the alias is a compile-time reference,
and every module naming the router as its facade recompiled with it. Ten
of web_kit's new edges were only that. The facade is now written as a
string, `facade: "LagrangeWeb.Router"`, which
`Gatehouse.Graph.References.facades/1` reads as the same module, as the
kernel's `ActorPersister` writes `@resource` (3.1). An alias still
reads; the older facades already recorded as rows are left to fall when
their package is next paid down.

Rechecked on 2026-11-06 for 2.3: the `routing` and `sandbox` rows cite
`lagrange_hosting` modules that `specify-the-core-before-more-tooling`
lists in `residue/hosting.md` as behaviour with no requirement. Their
ids are paid when each residue group's change states them, so 2.3 waits
for those changes, not for a re-cite here.

### D11. A data module names its readers, it does not reference them (decided in 3.3)

`Lagrange.Engine.RoleOptions` is pure data that the model and pipeline
DSLs, `Flow.Step` and `Pipelines.Read` read at compile time. Its
`all/0` paired each option with its default reader by alias, a runtime
reference to thirteen engine modules, so every compile-time user of the
list recompiled with any of them. The default readers are now written
as module names in strings and turned into modules when `all/0` reads
them, as the kernel's `ActorPersister` writes `@resource` (3.1). The
list keeps no engine dependency, and its six compile-time users fall
out of the report. A wrong name still fails the readers test, which
checks each reader is exported.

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
