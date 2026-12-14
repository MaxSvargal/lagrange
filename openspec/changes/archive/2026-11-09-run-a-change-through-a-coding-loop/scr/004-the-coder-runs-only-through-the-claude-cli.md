# SCR-004: `coding-loop/FR-7` runs the coder only through the Claude CLI as the loop's own account, so a Codex, Cursor or API credential cannot serve

Status: proposed

Recommended: accept; let a provider's kind (`coding-loop/FR-184`) run the coder, and let S2 refuse a kind that fails the adapter contract instead of refusing the `:api` tier.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-007`, `coding-loop/FR-007/S2`
Iterations affected: none; filed before implementation by `schedule-coder-turns-across-credentials` task 1.1
Cost to date on this criterion: $0.00

## Current text

> The loop SHALL run the coder through the agent CLI on the machine the
> loop runs on, launched by the loop with the worktree as the working
> directory, `--setting-sources project` and `--output-format
> stream-json`, and SHALL refuse to start when `loop: [tier:]` names any
> tier but `:delegated_cli`.

> #### Scenario: an API tier {#coding-loop/FR-007/S2}
> - **WHEN** the loop's configuration names the `:api` tier
> - **THEN** `mix lagrange.loop run` refuses to start and names the setting

## Why the loop cannot satisfy it

The approved change `schedule-coder-turns-across-credentials` adds
providers of kinds `claude_cli`, `codex_cli`, `cursor_cli` and `api`
(`coding-loop/FR-184`, `model-access/FR-075`). A `codex_cli` or `api`
provider runs no `claude` process and no `stream-json` flag, and an
`api` provider runs on the `:api` tier, which S2 refuses. Both
requirements cannot hold for the same loop.

## Fault layer

Spec

The requirement names one CLI and one tier; the newer approved change
names a contract any kind meets. The fault is in the older text.

## Proposed replacement

> The loop SHALL run the coder through the kind of the provider the pick
> chose (`coding-loop/FR-184`, `coding-loop/FR-185`), with the worktree
> as the working directory; the `claude_cli` kind launches the agent CLI
> with `--setting-sources project` and `--output-format stream-json`.
> The loop SHALL refuse at configuration a provider whose kind fails the
> adapter contract of `model-access/FR-075`, naming the provider and the
> item. (The `GATEHOUSE_ACTOR` and `GATEHOUSE_LOOP` sentences stay.)

> #### Scenario: a kind that fails the contract {#coding-loop/FR-007/S2}
> - **WHEN** the host profile declares a provider whose kind declares no mechanism for an item of the adapter contract
> - **THEN** the loop refuses that provider at configuration, naming it and the item, and the other providers serve

## Behavior change?

**YES**

A loop with providers of other kinds runs coder turns through them;
with no `providers` key the `default` provider of kind `claude_cli` runs
as today, so a loop without the key behaves as before.

## Blast radius

coupled
Capabilities affected: coding-loop, model-access

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (`coding-loop/FR-007` and S2)
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `coding-loop/FR-007/S2`

## Alternatives considered

- Keep FR-7 and allow only `claude_cli` providers under other accounts.
  Rejected: the owner decided on 2026-11-06 that Codex and Cursor
  accounts serve too.
- Keep S2 and offer the `api` kind only for the reviewer. Rejected: the
  `api` kind meets the contract through the product's hook commands
  (design D2), and placement (`coding-loop/FR-188`) already lets a
  product keep it from the coder.

## Decision

By:
Date:
Rationale:
