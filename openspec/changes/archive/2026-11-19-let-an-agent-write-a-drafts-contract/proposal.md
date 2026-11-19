## Why

The owner decided on 2026-11-18 that an agent may write a change's
`contract.yaml` while the change is a draft, and may not once it is
approved. Today every guard refuses the file whatever the change's
status: `contract-guard.sh` refuses any write to
`changes/*/contract.yaml`, and the `readonly` step and the plugin's Bash
guard refuse it whenever a product's `readonly:` names it (the step's
per-path check, `packages/gatehouse/lib/gatehouse/readonly.ex:52-56`, and
the Bash guard's, `packages/gatehouse_openspec/lib/gatehouse/open_spec/protected_paths.ex:267-277`,
before this change read no status). A product
without `openspec: [proposed_contract:]`, as RESHER is, has no other
place for a draft's contract, so the agent that drafts a change cannot
write the oracle a person then approves, and a person copies it by hand.

This supersedes the alternative rejected in
`keep-people-on-the-specs-and-agents-on-the-code` (design, "A proposed
contract is the planner's"): the status check it called one check more
is now the owner's rule. The contract stays the oracle a person
approves, because what an agent may edit ends at approval, and an
approval is a person's or the orchestrator's commit
(`verification/FR-1009`).

## What Changes

- **A draft's contract is writable** (`verification/FR-1342`): the
  `readonly` step and the plugin's write guards pass an agent's write to
  `changes/<id>/contract.yaml` when the change's `.openspec.yaml` reads
  `status: draft` in the working tree and the compared commit holds the
  change as a draft or not at all. The step compares with its base; a
  hook compares with `HEAD`.
- **An approved contract stays read-only**: a change past `draft` on
  either side, a change whose status the same diff moves back to
  `draft`, and an archived change's contract are refused as today.
- **The contract guard names the rule** (`testing/FR-1035` modified):
  its refusal says the change is approved and the contract is writable
  only in a draft.
- **The rule text follows**: the lane protocol skill, the reviewer's
  protected-path list and the agent docs say "an approved change's
  `contract.yaml`" where they say "any `contract.yaml`".

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1342`.
- `gates`: modifies `testing/FR-1035`.

## Impact

- `gatehouse`: `Gatehouse.Readonly` (`draft_contract?/3`, and the step
  passes a draft's contract).
- `gatehouse_openspec`: `priv/claude_plugin/scripts/contract-guard.sh`,
  `Gatehouse.OpenSpec.ProtectedPaths` (the Bash guard asks the same
  predicate), `priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`,
  `priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`,
  `priv/claude_plugin/skills/lagrange-reviewer/SKILL.md` and its
  `references/checks.md`.
- `docs/agents/conventions.md`, `docs/agents/issue-tracker.md`,
  `docs/agents/skills.md`.

## Consumers

- RESHER: `.claude/hooks/protected_paths.sh` with
  `config/readonly_paths.txt` refuses a draft's contract today. RESHER's
  `CLAUDE.md` takes the rule; its own hook keeps refusing until RESHER
  moves its list into `readonly:`
  (`guard-an-agents-writes-from-the-readonly-setting`, Consumers) or a
  person patches the hook.
  Cost: one `.openspec.yaml` read per refused contract path, and one
  `git show` of the compared commit's copy.
  Escape hatch: a product that wants every contract read-only keeps its
  own hook, or approves a change before anyone writes its contract.
- Lagrange: drafts keep `proposed/contract.yaml`
  (`openspec: [proposed_contract:]`); the guard no longer refuses a
  draft's `contract.yaml` beside it.

## Non-Goals

- The approve command and what it moves: a draft holding both
  `contract.yaml` and a proposed contract is approved as today
  (`verification/FR-1008`, `approve-a-products-contract-tests-and-amendments`).
- Status changes: an agent still never approves a change
  (`verification/FR-1009`), and this change does not let an agent move a
  status back to `draft`.
- The loop's plan run, which writes only `design.md`, `tasks.md` and the
  proposed contract of an approved change (`coding-loop/FR-017`).
- The write guard that replaces `contract-guard.sh`
  (`guard-an-agents-writes-from-the-readonly-setting`); it takes the
  predicate of this change, which binds every write guard.
- RESHER's own hook and list; RESHER changes them itself.

## Assumptions

- `draft` is the only status before approval. A legacy `proposed`, which
  `openspec: [renames:]` turns into `draft`, is not read as one: the
  status check repairs it first.
