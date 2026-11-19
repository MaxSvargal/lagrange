# SCR-004: FR-240/S6 says the default account sets no CLAUDE_CONFIG_DIR, FR-471 says it sets one

Status: rejected

Recommended: reject; SCR-005 unsets `CLAUDE_CONFIG_DIR` for the default account with no `config_dir:`, so FR-240/S6 holds as written.

<!-- Written by the agent implementing task 3.1 of this change, 2026-11-19. -->

## Trigger

Signature: infeasible-as-written
Criterion: `coding-loop/FR-240/S6` (change `spread-turns-over-one-loops-accounts`) against `coding-loop/FR-471/S1`, `S2`
Iterations affected: task 3.1 of this change, before its first commit
Cost to date on this criterion: $0.00

## Current text

> - **THEN** the turn's environment keeps `CLAUDE_CODE_OAUTH_TOKEN` and sets no `CLAUDE_CONFIG_DIR`

## Why the loop cannot satisfy it

`coding-loop/FR-471` requires the default account, the one a profile with
no `accounts:` runs on, to run each turn with `CLAUDE_CONFIG_DIR` set to
`loop: [config_dir:]` (default `~/.claude` of the loop's user). Both
cannot hold: a turn that sets no `CLAUDE_CONFIG_DIR` inherits the
caller's value, the leak FR-471 closes. The test of FR-240/S6
(`packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`, "with no
pool the turn keeps the loop's environment") now asserts the FR-471 value;
its `CLAUDE_CODE_OAUTH_TOKEN` assertion is unchanged.

## Fault layer

Spec

FR-240/S6 was written before the default account had a dir of its own.

## Proposed replacement

> - **THEN** the turn's environment keeps `CLAUDE_CODE_OAUTH_TOKEN` and sets `CLAUDE_CONFIG_DIR` to the default account's dir of `coding-loop/FR-471`

## Behavior change?

**YES**

A loop started with `CLAUDE_CONFIG_DIR` set and no `config_dir:` now runs
its turns under `~/.claude` of its user, as FR-471 and its migration plan
say.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] `spread-turns-over-one-loops-accounts` specs/coding-loop/spec.md: the replacement above for FR-240/S6
- [ ] `spread-turns-over-one-loops-accounts` contract.yaml: none; the scenario id stays
- [ ] tasks.md: none; task 3.1 carries the test's new assertion

## Alternatives considered

- B: keep S6 and set `CLAUDE_CONFIG_DIR` only when `config_dir:` is set.
  Rejected: FR-471/S2 requires the home default over the caller's value.

## Decision

By: person (orchestrator, standing permissions 12 and 13)
Date: 2026-11-19
Rationale: rejected as recommended; SCR-005 unsets `CLAUDE_CONFIG_DIR` for the default account with no `config_dir:`, so `coding-loop/FR-240/S6` holds as written and its text stays.
