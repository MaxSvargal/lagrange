## Context

The principles were written when a person reviewed what agents built.
The owner's working model since 2026-11-05 has no such step: people write
and approve specifications, agents write code, and the gates, the
reviewing agent and the runner decide whether it is done. The guarantee
Principle X exists for, that an agent does not grade itself, still holds:
the implementer is graded by the runner, the gates and another agent, and
approval of intent stays with a person.

## Decisions

- **Amend the principle rather than read around it.** `principle-x.patch`
  replaces Principle X's paragraph "Unattended work is bounded by blast
  radius", says where the sync check's blind spot now goes (line 47), and
  records the mechanisms that are still drafts under the Mechanism Rule.
  The arbitration table keeps "Approach within an approved contract: an
  independent agent, logged", which already says the same thing.
  Trade, stated as the Governance section asks: the person's code review
  is gone as a last layer for the critical areas. What replaces it is the
  approved specification and contract (oracles independent of the code,
  Principle IX), a reviewer on another model, mutants in the diff, and
  the derived isolation tests of the kits. A defect no oracle names can
  ship; it is caught by the product's own telemetry and becomes a test.
- **Approval is a command, by name.** `mix gatehouse.openspec.approve 24
  25 26` edits each change's status through the dialect and, with
  `--commit`, makes one commit naming the person. A change that does not
  validate is named and skipped, and the rest are approved: one bad draft
  does not hold the others. There is no "approve everything ready": the
  person names what they read, from the derived roadmap's list of drafts
  waiting for approval (`verification/FR-1011`).
- **Three actors.** `GATEHOUSE_ACTOR=agent` marks an agent session's diff
  (`grade-what-an-agent-changed` sets it in the plugin's `precommit.sh`),
  `runner` marks the loop's own commits (archive, revert, approval by a
  rule), and unset is a person. The approve command refuses both named
  actors; `approve-small-work-by-a-standing-rule` lets the runner approve
  by a rule and nothing else. The status check refuses an agent's diff
  that sets `approved`, so a coder or planner cannot approve its own work
  even with write access to the metadata.
- **A review on file.** The spec reviewer
  (`start-a-loop-when-a-change-is-approved`) writes its findings to the
  change's `review.md`; approve prints that file before it approves, so
  the person reads the findings where they act, and `gatehouse_openspec`
  needs nothing from the loop's database.
- **One stored fact, not two.** `autonomy:` is removed, not checked
  against the radius: a derived field that is checked is still a second
  place to edit. Tools that need "how much judging" read the radius.

## Reuse record

- `Gatehouse.OpenSpec.Status` and `mix gatehouse.openspec.status --fix`,
  which already rewrite metadata (renames, draft to in-progress).
- `Gatehouse.OpenSpec.Metadata` from `read-a-products-openspec-dialect`
  (`verification/FR-1024`) to read and write `x-status` and `x-autonomy`.
- `GATEHOUSE_ACTOR` from `grade-what-an-agent-changed`.

## Amendment record

- **Principle affected:** X, the paragraph "Unattended work is bounded by
  blast radius", plus one sentence of Principle III's Mechanism and one
  of Governance's Mechanism Rule. `principle-x.patch` in this folder holds
  all three; a person applies it with `git apply`.
- **What disqualified the old choice:** a person writes no code and reviews
  none, so "human-authored" and "a person reviews the result" named acts
  nobody performs. The real permission boundary is approval.
- **Version:** MAJOR, a redefinition. The file states no version line, so the
  bump is recorded here and in the commit that applies the patch.
- **Where this record lives:** the shipped defaults have no records folder;
  this design is the record and the archive keeps it.

### Sync Impact Report

| Artifact | Update |
|---|---|
| `packages/gatehouse_openspec/priv/openspec/principles.md` | the patch: X, line 47, the Mechanism Rule's gap |
| `principles.md` "human-authored means ratified" (lines 198-210) | none: ratifying an amendment is approving it, still a person's act |
| `principles.md` Development Workflow, "Archive ... belongs to the runner or a human" | none: it already says so |
| `openspec/config.yaml` ("Archive ... is a human act", the autonomy rules) | archive belongs to the runner after its finish checks; `critical` reads "a person approves the contract" |
| `docs/agents/triage-labels.md` | `ready-for-agent` is `status: approved`; `ready-for-human` names an open ask; no `human-authored` |
| `docs/agents/conventions.md` | the metadata block has no `autonomy:` |
| `docs/agents/issue-tracker.md`, `skills.md`, `domain.md`, `baseline-and-collisions.md` | each line that names `autonomy` or a person's code review |
| a product's methodology document | the review step after the gates is the reviewing agent |
| coding-loop FR-019, FR-020 | already written against the new text |
| `approve-small-work-by-a-standing-rule` | the standing rules the new text names |

## Risks / Trade-offs

- **The critical areas lose a person's eyes on the code.** See the trade
  above; the finish checks for `critical` are the compensation, and they
  are configured, so a product can add more.
- **A chat approves for the person.** The loop's MCP `approve` tool runs
  the command as the person, and nothing in the command can tell the
  person's keystroke from the chat agent's call. The guard is the
  harness asking before each call of a tool that is not pre-approved;
  the patch states this gap.

## Enforcement

The approve command refuses an agent and a runner actor; the status check
refuses an agent's diff that sets `approved`; the `autonomy:` finding is a
status check finding. The principle text is applied by a person under the
amendment procedure; the agent drafts it here.

## Open Questions

None.
