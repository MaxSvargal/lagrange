# SCR-005: FR-471/S2 names `~/.claude` in the turn, and the CLI on macOS then reads as signed out

Status: accepted

Recommended: accept; with no `config_dir:` the default account's turn unsets `CLAUDE_CONFIG_DIR`, and SCR-004 is rejected as no longer needed.

<!-- Written by the agent of lane task-commit-names, 2026-11-19, after the loop rehearsal of this lane failed. -->

## Trigger

Signature: infeasible-as-written
Criterion: `coding-loop/FR-471/S2`
Iterations affected: `mix lagrange.loop rehearse` on this lane's tree, for every approved change
Cost to date on this criterion: $0.00

## Current text

> - **THEN** the agent's environment holds `CLAUDE_CONFIG_DIR` naming `.claude` under the loop user's home

## Why the loop cannot satisfy it

The agent CLI on macOS keeps its sign-in in the keychain under an entry
chosen by whether `CLAUDE_CONFIG_DIR` is set, not by the dir it names. On
the owner's Mac, `claude auth status` reports `"loggedIn": true` and
`CLAUDE_CONFIG_DIR=$HOME/.claude claude auth status` reports
`"loggedIn": false`. With S2 as written, every local loop with no
`config_dir:` runs its turns signed out: the rehearsal of this lane ended
`harness fault: agent CLI not signed in` on its first turn, for
`encrypt-connection-credentials-at-rest`,
`keep-each-seat-full-of-coding-sessions` and this change.

## Fault layer

Spec

S2 assumed that naming the CLI's own default dir changes nothing.

## Proposed replacement

> - **THEN** the agent's environment unsets `CLAUDE_CONFIG_DIR`, so the CLI reads its own default `.claude` under the loop user's home, and the account's limit hold reads that dir

And in the requirement text, "SHALL run each turn with `CLAUDE_CONFIG_DIR`
set to `loop: [config_dir:]` (default `~/.claude` of the user the loop
runs as)" reads "SHALL run each turn with `CLAUDE_CONFIG_DIR` set to
`loop: [config_dir:]`, or unset when it names none, so the CLI reads its
default `~/.claude` of the user the loop runs as".

## Behavior change?

**YES**

A loop with no `config_dir:` runs its turns with `CLAUDE_CONFIG_DIR`
removed from the environment instead of set to `~/.claude`. The caller's
value still never reaches the turn, as S1 and the requirement require.
`coding-loop/FR-240/S6` ("sets no `CLAUDE_CONFIG_DIR`") then holds as
written, so SCR-004 is not needed.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md of this change: the replacement above for FR-471 and its S2
- [x] contract.yaml: none; the scenario id stays
- [x] tasks.md: task 3.1 notes name the unset default
- [x] SCR-004: rejected, FR-240/S6 unchanged

## Alternatives considered

- A: keep S2 and ask each Mac loop to set `config_dir:` and sign in under
  it. Rejected: every person's local loop breaks on upgrade, and the
  sign-in check of S3 would refuse each start until they sign in again.
- B: set `CLAUDE_CONFIG_DIR` only on Linux. Rejected: the keychain rule
  is the CLI's, and a platform branch hides it.

## Decision

By: person (orchestrator, standing permissions 12 and 13)
Date: 2026-11-19
Rationale: accepted as recommended; naming the CLI's own default dir signs every Mac loop out, and the rehearsals of this lane converged once the default account unset the variable (commit 25e9bf908). The caller's dir still never reaches the turn. Blast radius contained.
