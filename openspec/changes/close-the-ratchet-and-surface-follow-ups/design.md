## Context

`give-every-ratchet-an-owner-and-an-end` made every debt row carry an
owner and an end date (`testing/FR-929`). `pay-down-the-ratchet-rows`
paid what code could pay and left the rest with reasons (its D7 to D9).
`version-the-public-surface` and `declare-the-public-surface-in-one-place`
built the snapshot, the upgrade dry run and the env-read rows, and their
lanes listed what they did not finish. This change closes the items that
fall in the `testing` capability and the code gaps against requirements
that already exist; the rest is named in the proposal's Non-Goals with
its owner.

## Decisions

### D1. A forced edge is checked, not trusted

A `forced: <section>` row has no date, because no date can be met; it is
checked instead. The debt check reads the source file's AST, finds each
`<section> do ... end` call, expands the aliases in scope, and passes the
row when one of them references the module the target file defines. A
row whose section no longer names the target fails, so the row goes as
soon as the DSL stops forcing it. Alternatives: re-date the rows every
quarter (rejected: churn with no information); exempt the file (rejected:
an exemption never ends, and nothing tells when the edge stops being
forced).

### D2. Which edges move to `forced:`

Only the eight rows that `pay-down-the-ratchet-rows` D9 names: five
`-> Checks.ProductAllows` (`policies`), `Outbox -> Outbox.SignalReceipt`
and the two `BoundSession` rows (`resources` or `policies`, whichever
the file shows). The other dated rows stay debt; each is payable by code.

### D3. `--write` lowers only

`CitedIds.write/1` reads the current rows and writes `min(row, count)`
per namespace, drops a namespace at 0, keeps a namespace whose count is
above its row at its row, and prints the ones it kept. A deliberate rise
is a hand edit in a commit that says why, as `testing/FR-059` allows.
This is the same rule `testing/FR-930` states for limit rows.

### D4. `testing/FR-086` is adopted from the code

The text is written from `LagrangeTestKit.Bucket`'s behaviour, not copied
from Axonn's history: the code is what runs. The scenarios run against a
stub admin API (a `Plug` on a free port), not a live Garage.

### D5. The engine's options row

`on_bound` stays: `park-a-flow-on-a-spent-bound` declares it. The
baseline is rewritten with `mix gatehouse.surface --write`. The options
row is a limit; it is set to the count by the kind's headroom rule of
`testing/FR-930` in the same commit, which names the change that added
the option. The task first looks for an option the surface reports as
unused by every consumer and removes it instead, if one exists.

### D6. Env reads go to the Config module

Each read over its row moves behind the package's `<Root>.Config`
(`platform/FR-042`), or, when the value is a compile-time constant, to a
module attribute read once in Config. No row rises.

### D7. Aliases are expanded without compiling

The dry run reads each product file's AST, collects `alias` forms (with
`as:` and the multi-alias brace form), and expands a call's first
segment before matching. A name built at run time stays unmatched, and
the dry run says so once per file that uses `Module.concat/1` or
`apply/3` with a non-literal module.

### D8. `events/0` is followed one call deep

When `events/0`'s body is a remote call to a function in the same
package, the reader interprets that function's literal list. Deeper
chains are reported as unread, naming the module, instead of adding no
rows silently.

## Reuse record

- `Gatehouse.Bookkeeping.Debt` and `Gatehouse.Bookkeeping.numbered/2`:
  the row parser gains one field.
- `Gatehouse.OpenSpec.CitedIds.counts/1` and `Lowered`: reused by D3.
- `Gatehouse.PackageSurface.env_reads/1` and `unused_options/2`: the
  measures for D5 and D6.
- `Gatehouse.PackageSurface.Api` `declared/2` (the `events/0` reader) and
  the dry run of `mix lagrange.upgrade`: extended in place.
- `LagrangeTestKit.Bucket`: graded, unchanged.

## Enforcement

`testing/FR-1049`, `FR-086` and `FR-298/S3` by the tests the contract
names. D5 and D6 by the `package_surface` step and `platform/FR-042/S1`.
D7 by `platform/FR-100/S1`, D8 by `platform/FR-099/S1`, each with a new
case the task names.

## Risks / Trade-offs

- **A `forced:` row is debt that never ends.** It ends when the DSL stops
  naming the target, which the check sees; a person can still pay it by
  restructuring the module.
- **Adopting `testing/FR-086` from the code freezes what the code does.**
  The scenarios grade the behaviour a test run relies on, not the bucket
  name format beyond the OS process.

## Open Questions

None.
