
# SCR-001: this change and split-the-testing-capability edit `testing/FR-301` with no order

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: contradiction
Criterion: `testing/FR-301`
Iterations affected: 0 (found by the overlap scan drafted as `verification/FR-1137`)
Cost to date on this criterion: $0.00

## Current text

`.openspec.yaml` of this change (newest copy, `lane/ratchets`, approved, 4/7):

```yaml
depends_on: [give-every-ratchet-an-owner-and-an-end, make-the-gates-agree, hand-back-a-lane-after-a-trial-merge]
```

This change MODIFIES `testing/FR-301` in `specs/testing/spec.md`.
`split-the-testing-capability` (approved, 0/8, `main`) REMOVES it from
`testing` and ADDS it to `gates`. Neither reaches the other through
`depends_on`.

## Why the loop cannot satisfy it

If `split-the-testing-capability` archived second without rerunning its
move script, `gates` would receive the old text and this change's edit
would be lost. If it archived first, this change's MODIFIED block would
name a requirement `testing` no longer holds. Nothing records which
order applies.

## Fault layer

Spec

## Proposed replacement

`.openspec.yaml`:

```yaml
depends_on: [give-every-ratchet-an-owner-and-an-end, make-the-gates-agree, hand-back-a-lane-after-a-trial-merge, split-the-testing-capability]
```

The spec delta's text is unchanged: `split-the-testing-capability`
moves `testing/FR-301` verbatim with `main`'s text (its SCR-001), and this
change's block is already that text plus its own edit.

## Behavior change?

**NO**

The requirement's text after both archives is this change's block, as
it would be today if this change archived last. The line records the
order `split-the-testing-capability`'s SCR-001 chooses.

## Blast radius

contained
Capabilities affected: testing, gates

## Downstream regeneration required

- [ ] `.openspec.yaml` (`depends_on:`)
- [ ] specs/: the block moves, verbatim, from `specs/testing/spec.md` to `specs/gates/spec.md` in `split-the-testing-capability`'s archive commit (its design D4 and task 3.1)
- [ ] none of contract.yaml, tasks.md or tests

## Alternatives considered

- `split-the-testing-capability` lands after this change. Rejected: that
  change has three approved dependants, and this change cannot archive before `make-the-gates-agree` (0 of 10).

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; this change still MODIFIES testing/FR-301 and split-the-testing-capability still moves it with main's text, so split-the-testing-capability is appended to today's depends_on (which since names rebuild-the-gates-on-one-check-kernel); spec text unchanged.
