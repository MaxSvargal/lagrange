# SCR-002: `coding-loop/FR-13` holds every loop of the account and always resumes the same session, so a second credential cannot take a batch a spent one stopped

Status: accepted

Recommended: accept; a `:quota` holds its provider only, and a reset later than `switch_after` ends the batch, whose rest starts fresh on another provider.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-013`, `coding-loop/FR-013/S1`
Iterations affected: none; filed before implementation by `schedule-coder-turns-across-credentials` task 1.1
Cost to date on this criterion: $0.00

## Current text

> It SHALL hold every loop running on the refused turn's account
> (`coding-loop/FR-011`) until the refusal's reset time, or for the
> configured `limit_wait` when the refusal names none, and SHALL NOT hold
> a loop on another account. An account is the agent CLI's configuration
> directory (`CLAUDE_CONFIG_DIR`, else `~/.claude`), where its sign-in
> and its usage limit live. [...] and then resume the refused turn's
> coder session.

## Why the loop cannot satisfy it

`coding-loop/FR-185` and `coding-loop/FR-186` of the approved change
`schedule-coder-turns-across-credentials` make a `:quota` hold its
provider (one credential of any kind, not only a Claude config
directory) and, when the reset is more than `switch_after` away, end
the batch so its remaining tasks start a fresh session on another
provider. FR-13 says the refused session always resumes, and defines
an account only as a Claude configuration directory. Both cannot hold
for a reset past `switch_after`.

## Fault layer

Spec

## Proposed replacement

> It SHALL hold the refused turn's provider (`coding-loop/FR-184`; with
> no providers declared, the `default` provider, the agent CLI's
> configuration directory) until the refusal's reset time, or for the
> configured `limit_wait` when the refusal names none, and SHALL NOT hold
> another provider. When the reset is within `loop: [switch_after:]`
> (default 15 minutes) the batch SHALL wait and resume the refused
> session on the same provider; when it is later or names none, the
> batch SHALL end with its diff kept, and its remaining tasks SHALL start
> a fresh session on the next pick (`coding-loop/FR-185`).

S1 gains a GIVEN: "a single provider, or a reset within `switch_after`".

## Behavior change?

**YES**

A loop with one provider (no `providers` key) has no other provider to
pick; its batch waits for the reset as today. With two or more
providers, a long `:quota` moves the batch.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (`coding-loop/FR-013` and S1)
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `coding-loop/FR-013/S1`, `S2`, `S4`

## Alternatives considered

- Always resume the same session and only let new batches pick another
  provider. Rejected: a batch started on a provider spent until next
  week would wait days while others are free.
- Move the session itself to the other provider. Rejected: sessions are
  harness- and account-bound (design D4, D6).

## Decision

By: orchestrator
Date: 2026-12-30
Rationale: Accepted under the owner's standing grant 13 after review: a spent credential holds only itself, and a batch does not wait days for one while another is free. With one provider nothing changes.
