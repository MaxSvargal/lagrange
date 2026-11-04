## Context

The principles were written when a person reviewed what agents built.
The owner's working model since 2026-11-05 has no such step: people write
and approve specifications, agents write code, and the gates, the
reviewing agent and the runner decide whether it is done. The guarantee
Principle X exists for, that an agent does not grade itself, still holds:
the implementer is graded by the runner, the gates and another agent, and
approval of intent stays with a person.

## Decisions

- **Amend the principle rather than read around it.** Principle X's
  paragraph "Unattended work is bounded by blast radius" is replaced by:

  > **People own the specification; agents own the code.** A person's
  > acts are approving a change (its proposal, specifications and
  > contract), answering an ask or a Spec Change Request, amending these
  > principles, and writing a standing approval rule. A person neither
  > writes nor reviews code. Code is written by an implementing agent and
  > judged by the gates and by an independent reviewing agent, and the runner archives a change whose
  > gates and review passed. Blast radius sets how much judging a change
  > gets before it is archived, not who writes or reads it: a change to
  > tenant context propagation, sandbox boundaries, credential handling,
  > billing and metering, or data offboarding is archived only after a
  > review on a model other than the implementer's and a mutation run over
  > its diff. An agent may draft such a change's specification. A person
  > approves one by one every change that holds a specification or a
  > contract, or whose radius is above `contained`; other maintenance may
  > be approved by a standing rule a person wrote, which the runner pauses
  > when its record turns bad (`approve-small-work-by-a-standing-rule`).

  The arbitration table keeps "Approach within an approved contract: an
  independent agent, logged", which already says the same thing.
  Trade, stated as the Governance section asks: the person's code review
  is gone as a last layer for the critical areas. What replaces it is the
  approved specification and contract (oracles independent of the code,
  Principle IX), a reviewer on another model, mutants in the diff, and
  the derived isolation tests of the kits. A defect no oracle names can
  ship; it is caught by the product's own telemetry and becomes a test.
- **Approval is a command, so it is one act for many changes.**
  `mix gatehouse.openspec.approve 24 25 26` or `--ready` edits each
  change's status through the product's dialect and, with `--commit`,
  makes one commit naming the person. A change that does not validate is
  named and skipped, and the rest are approved: one bad draft does not
  hold a wave.
- **The agent rule sits in the execution path.** The actor is
  `GATEHOUSE_ACTOR`, as for read-only paths
  (`grade-what-an-agent-changed`). An agent's diff that sets `approved`
  is refused by the status check, so a coder or planner cannot approve
  its own work even with write access to the metadata.
- **One stored fact, not two.** `autonomy:` is removed, not checked
  against the radius: a derived field that is checked is still a second
  place to edit. Tools that need "how much judging" read the radius.

## Reuse record

- `Gatehouse.OpenSpec.Status` and `mix gatehouse.openspec.status --fix`,
  which already rewrite metadata (renames, draft to in-progress).
- The dialect mapping (`read-a-products-openspec-dialect`) for
  `x-status` and `x-autonomy`.
- `GATEHOUSE_ACTOR` from `grade-what-an-agent-changed`.

## Amendment record

- **Principle affected:** X, the paragraph "Unattended work is bounded by
  blast radius". `principle-x.patch` in this folder replaces it; a person
  applies it with `git apply`.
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
| `packages/gatehouse_openspec/priv/openspec/principles.md` | the patch |
| a product's `openspec/config.yaml` autonomy rules | `critical` reads "a person approves the contract"; no person review of the result |
| a product's methodology document | the review step after the gates is the reviewing agent |
| a product's roadmap or its reading notes | the radius line drops "the result before archiving" |
| coding-loop FR-019, FR-020 | already written against the new text |
| `approve-small-work-by-a-standing-rule` | the standing rules the new text names |

## Risks / Trade-offs

- **The critical areas lose a person's eyes on the code.** See the trade
  above; the finish checks for `critical` are the compensation, and they
  are configured, so a product can add more.
- **`--ready` approves more than a person read.** It approves only planned
  drafts that validate, and prints each one, so a person runs it after
  reading the derived roadmap's list of drafts waiting for approval.

## Enforcement

The approve command refuses an agent actor; the status check refuses an
agent's diff that sets `approved`; the `autonomy:` finding is a status
check finding. The principle text is applied by a person under the
amendment procedure; the agent drafts it here.

## Open Questions

None.
