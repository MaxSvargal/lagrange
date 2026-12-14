# SCR-001: `coding-loop/FR-60` and `FR-061` key the ledger and calibration by a Claude account and the Claude plans, so a Codex, Cursor or API provider has no row

Status: proposed

Recommended: accept; key ledger rows, calibration and pace by provider (`coding-loop/FR-187`), and count turns against `weekly_turns` for a kind that reports no usage.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-060`, `coding-loop/FR-060/S4`, `coding-loop/FR-061`
Iterations affected: none; filed before implementation by `schedule-coder-turns-across-credentials` task 1.1
Cost to date on this criterion: $0.00

## Current text

> into a ledger keyed by agent account, week and model. A turn belongs
> to the account its session ran under [...] A week with a turn that
> reported no usage SHALL be marked incomplete wherever its figures are
> shown.

> `loop: [plan:]` SHALL name the subscription plan, `:max_5x` or
> `:max_20x`. The loop SHALL hold, per agent account and model, the
> weighted tokens that use one percent of the plan's weekly allowance

## Why the loop cannot satisfy it

`coding-loop/FR-187` of the approved change
`schedule-coder-turns-across-credentials` keys the ledger by provider,
takes `plan`, `weekly_tokens` and `reserve` per provider, and counts a
`:not_reported` turn against `weekly_turns` with no estimated tokens.
FR-60 keys by "agent account" (a Claude config directory) and marks a
week with an unreported turn incomplete; FR-061 takes one `loop: [plan:]`
of Claude plans. A `codex_cli` provider with `weekly_tokens` and a
`cursor_cli` provider with `weekly_turns` fit neither.

## Fault layer

Spec

## Proposed replacement

> into a ledger keyed by provider (`coding-loop/FR-184`), week and model.
> A turn belongs to the provider its session ran on [...] A turn whose
> kind declares usage `:not_reported` SHALL be recorded as one turn with
> no tokens and counted against the provider's `weekly_turns`; a week
> with a turn of a reporting kind that reported no usage SHALL be marked
> incomplete wherever its figures are shown.

> The provider's `plan` (else `loop: [plan:]`) SHALL name the
> subscription plan. The loop SHALL hold, per provider and model, the
> weighted tokens that use one percent of the provider's weekly
> allowance [...]

Existing rows migrate to provider `default`.

## Behavior change?

**YES**

With no `providers` key every row is the `default` provider's, which is
today's single account, so a loop without the key reads and paces as
before.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (`coding-loop/FR-060`, `coding-loop/FR-061`)
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `coding-loop/FR-060/S4`, `S5`

## Alternatives considered

- Keep the account key and map a provider to a synthetic account.
  Rejected: two kinds under one Unix account would share one row while
  their limits differ (design D1).
- Estimate tokens for unreported turns. Rejected by design D5: an
  estimate paces on a number nobody measured.

## Decision

By:
Date:
Rationale:
