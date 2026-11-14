## Context

The principles were written when a person reviewed what agents built.
The owner's working model since 2026-11-05 has no such step: people write
and approve specifications, agents write code, and the gates, the
reviewing agent and the runner decide whether it is done. The guarantee
Principle X exists for, that an agent does not grade itself, still holds:
the implementer is graded by the runner, the gates and another agent, and
approval of intent stays with a person.

## Decisions

- **Amend the principle rather than read around it.** `person/002-principle-x.patch`
  replaces Principle X's paragraph "Unattended work is bounded by blast
  radius", adds one on the reviewing agent deciding a Spec Change
  Request, amends the arbitration table's row "Requirement scope, or any
  behavior change" and the Authority gate (which forbade an unattended
  run on a critical area), says where the sync check's blind spot now
  goes (line 47), and records the mechanisms that are still drafts under
  the Mechanism Rule. The arbitration table keeps "Approach within an
  approved contract: an independent agent, logged", which already says
  the same thing.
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
- **Three actors.** `GATEHOUSE_ACTOR` takes the values
  `verification/FR-1003` defines: `agent` marks an agent session's diff,
  `runner` the loop's own commits (an archive, an accepted change
  request), and unset is a person. The approve command refuses both named
  actors. The status check refuses an agent's diff that sets `approved`,
  so a coder cannot approve its own work even with write access to the
  metadata.
- **The reviewing agent decides most change requests.** The owner's
  review (2026-11-05) made a person the last step of the loop's ladder,
  not the first: repairs, one restart, a change request, the reviewer
  (`coding-loop/FR-035` in `review-and-land-a-finished-change`). The
  principle names the limits so the loop cannot widen them: the
  deterministic checks first, the other model, and the exceptions that
  stay a person's (two rejections or no decision, a file outside the
  change, an archived requirement, a principle, a `critical` change,
  tenant isolation, money, security, lost data, a breaker). Trade: a
  person no longer reads every behavior change of a draft before code is
  written to it; each accepted request is one runner commit a person can
  read and revert, and reverts trip the breaker.
- **Six roles: a person, an orchestrator, a runner and three agents**
  (owner's decision, 2026-11-05; amended by SCR-001, owner, 2026-11-05).
  Roles follow the table of `drive-a-loop-from-a-chat-within-limits`:
  the person; the orchestrator (the chat session that drives the loop
  through `mix lagrange.loop mcp` or the commands run outside
  `GATEHOUSE_ACTOR=agent`); the runner (deterministic code); and the
  planner, coder and reviewer agents, which never approve and never
  write `contract.yaml`. The orchestrator approves on its own what needs
  no person. The person decides only the escalation list: a change to
  the principles or the product's OpenSpec configuration; an unresolved
  spec-reviewer finding or a contradiction between specs; a contract
  that widens the blast radius beyond the proposal or touches tenant
  isolation, money or quantity semantics, security, or data deletion; a
  production deploy or a push to a remote; spending over the weekly
  budget or lifting a budget hold. A staging deploy, its failure and a
  staging pause are not on the list; they are the orchestrator's. The
  runner, not the orchestrator, computes each item's addressee from the
  item alone (`coding-loop/FR-054`): items on the list go to the person
  through `on_wait`, every other item queues for the orchestrator, and
  the orchestrator may re-address one to the person with `escalate` but
  may not keep a listed item from the person. The orchestrator puts each
  question it raises with the person as one question with options A, B
  and C and a recommendation. The approve command enforces the part a file can
  show: `--by orchestrator` refuses a change that edits the principles
  or the `openspec:` settings, a `critical` change (the radius that
  names tenant isolation, money, security and lost data), and a proposed
  contract naming a resource or app its proposal does not
  (`verification/FR-1008/S6`). The rest of the list (a reviewer's
  finding, a contradiction, a deploy, a push, the budget) is the
  orchestrator's judgment, with the same gap the patch records: nothing
  in the command tells an orchestrator's call from a person's keystroke.
  Nobody, the orchestrator included, writes `contract.yaml` by hand: it
  arrives only through the approve command's move of
  `proposed/contract.yaml`, in a commit whose trailers name who
  approved and under which rule; the hook keeps refusing direct writes
  for every role, and the command refuses `GATEHOUSE_ACTOR=agent`.
  Alternative: a person approves every change (rejected by the owner:
  it holds work that resolves automatically on a person who would only
  repeat the orchestrator's check).
- **The plan carries the person's approval by a written rule.** The
  owner's decision (2026-11-05): a person approves the proposal and
  specs, and the plan follows without a second approval
  (`coding-loop/FR-027` in `start-a-loop-when-a-change-is-approved`,
  `plan_approval: auto` by default). The patch says so in Principle X,
  so the principle and the loop cannot drift: the rule is the person's
  act, written in `.gatehouse.exs`; the reviewing agent can only return
  a plan to a person, never approve one; and each plan landed this way
  names the rule and the commit that last changed it, the audit shape of
  `approve-small-work-by-a-standing-rule`. Alternative: keep the plan in
  the person's approval (rejected by the owner: it puts a person between
  every approved change and its start for a document the reviewer reads
  anyway).
- **A person may review results, and must accept a critical one.** The
  earlier patch said a person neither writes nor reviews code. The
  owner's decision (2026-11-05) adds a review of each landed result by
  agents and people (`coding-loop/FR-043`, `FR-044` in
  `review-and-land-a-finished-change`), after landing for most changes
  and before it for `critical` ones. The patch now says a person writes
  no code, may review and reject any result, and accepts a critical
  change's result before it lands; the Authority gate says the same.
- **A proposed contract is the planner's, and a check reads it**
  (`verification/FR-1033`). Agents may not write `contract.yaml`, so the
  loop's planner and this repository's spec lanes had no checked place
  for a contract before approval; lanes kept contract drafts in a
  directory outside the repository
  (`lagrange-wt/contract-drafts-2026-11-05/`), where no check compared
  them with their change and a person copied them by hand. Lagrange now
  sets `proposed_contract: "proposed/contract.yaml"`, the planner and
  lanes write there, the approve command already moves it into place
  (`verification/FR-1008/S4`), and `mix gatehouse.openspec.check` fails
  on a proposed contract that does not parse, lists a scenario its
  change's specs do not hold, or omits a scenario a task verifies. Once
  this lands the external directory is retired: its files move into
  each change's `proposed/contract.yaml` and nothing new is written
  there. Alternative: let agents write `contract.yaml` in a draft
  (rejected: the contract is the oracle a person approves, and a file an
  agent may edit before approval and not after is one status check
  more than a separate path).
- **One stored fact, not two.** `autonomy:` is removed, not checked
  against the radius: a derived field that is checked is still a second
  place to edit. Tools that need "how much judging" read the radius.

## Reuse record

- `Gatehouse.OpenSpec.Status` and `mix gatehouse.openspec.status --fix`,
  which already rewrite metadata (renames, draft to in-progress).
- `Gatehouse.OpenSpec.Metadata` from `read-a-products-openspec-dialect`
  (`verification/FR-1024`) to read and write `status` and `autonomy`.
- `GATEHOUSE_ACTOR` from `grade-what-an-agent-changed`.

## Amendment record

- **Principle affected:** X, the paragraph "Unattended work is bounded by
  blast radius" and a new paragraph on deciding a Spec Change Request,
  the arbitration table's behavior-change row and the Authority gate,
  plus one sentence of Principle III's Mechanism and one of Governance's
  Mechanism Rule. `person/002-principle-x.patch` in this folder holds them all; a
  person applies it with `git apply`.
- **What disqualified the old choice:** a person writes no code and
  reads no diff before most changes land, so "human-authored" and "a
  person reviews under review" named acts nobody performs. The real permission boundary is approval.
- **Version:** MAJOR, a redefinition. The file states no version line, so the
  bump is recorded here and in the commit that applies the patch.
- **Where this record lives:** the shipped defaults have no records folder;
  this design is the record and the archive keeps it.
- **Second amendment, `person/001-principle-x-roles.patch` (cause: SCR-001, accepted
  by the owner 2026-11-05).** `person/002-principle-x.patch` is applied; the owner
  then accepted SCR-001, and the decision "Six roles" above replaced
  "Three roles". The applied paragraph "People own the specification;
  agents own the code" still names three roles, "a push" and "the
  budget", and no addressee rule. `person/001-principle-x-roles.patch`, written
  against the text as applied, names six roles (a person, an
  orchestrator, the runner and three agents), reads "a push to a remote"
  and "spending over the weekly budget or lifting a budget hold", puts a
  staging deploy, its failure and a staging pause with the orchestrator,
  and says the runner addresses each item from the item alone: a listed
  item goes to the person, any other queues for the orchestrator, which
  may pass one to the person but may not keep a listed one from them.
  The Mechanism Rule's recorded gap adds the runner's addressing
  (`coding-loop/FR-054`, a draft until it lands); until then the
  orchestrator brings each listed item to the person. The Authority gate
  names neither the roles nor the list and is unchanged. What
  disqualified the applied text: it contradicts the owner's decision.
  Version: MINOR, guidance materially expanded (the addressee rule and
  the staging boundary); no guarantee is reduced, so no trade is stated.
  A person applies it with `git apply` after `person/002-principle-x.patch`.

### Sync Impact Report

| Artifact | Update |
|---|---|
| `packages/gatehouse_openspec/priv/openspec/principles.md` | the patch: X, the arbitration row, the Authority gate, line 47, the Mechanism Rule's gap |
| `packages/gatehouse_openspec/priv/openspec/principles.md`, after SCR-001 | `person/001-principle-x-roles.patch`: X's roles paragraph (six roles, the list as amended, the staging boundary, the runner's addressee rule) and the Mechanism Rule's gap |
| `drive-a-loop-from-a-chat-within-limits` (`coding-loop/FR-054`) | none: the patch states its addressee rule and roles table as written |
| `principles.md` "human-authored means ratified" (lines 198-210) | none: ratifying an amendment is approving it, still a person's act |
| `principles.md` Development Workflow, "Archive ... belongs to the runner or a human" | none: it already says so |
| `openspec/config.yaml` ("Archive ... is a human act", the autonomy rules) | archive belongs to the runner after its finish checks; `critical` reads "a person approves the specification, and the contract unless `plan_approval: auto`, and accepts the result before it lands" |
| `docs/agents/triage-labels.md` | `ready-for-agent` is `status: approved`; `ready-for-human` names an open ask; no `human-authored` |
| `docs/agents/conventions.md` | the metadata block has no `autonomy:` |
| `docs/agents/issue-tracker.md`, `skills.md`, `domain.md`, `baseline-and-collisions.md` | each line that names `autonomy` or a person's code review |
| a product's methodology document | the review step after the gates is the reviewing agent |
| `packages/gatehouse_openspec/priv/openspec/templates/scr.md`, "Behavior change?" | "If YES: a human must decide" becomes "If YES: the reviewing agent or a person decides, as Principle X says" |
| coding-loop FR-019, FR-020, FR-035, FR-036 | already written against the new text |
| `approve-small-work-by-a-standing-rule` | none: deferred; the new text names one standing rule, `plan_approval: auto`, whose audit shape that draft defines |
| `.gatehouse.exs` | `openspec: [proposed_contract: "proposed/contract.yaml"]` (`verification/FR-1033`) |

## Implementation decisions (tasks 1.1 to 1.3)

- The actor is `Gatehouse.Actor.current/0` and the base is
  `Gatehouse.Base`, both in the `gatehouse` package, which owns
  `verification/FR-1003` and may read the OS env. The status check reads
  a change's former `status:` with `Gatehouse.Base.show/3`, at the commit
  where HEAD left the base, so a base HEAD shares no commit with finds
  nothing. There is no second actor or base resolver.
- `Gatehouse.OpenSpec.Approve.approve/3` is the one approval path. The mix
  task calls it with `by: :person` and refuses `agent` and `runner`
  before it; the runner's plan approval (`coding-loop/FR-027`) calls it
  with `by: {:rule, rule}` and `person:`, and its trailers read
  `Approved-By: runner`, `Approval-Rule: <rule>`, `Person:`. An agent is
  refused in both. It carries `@doc false` until a caller outside its
  package exists (`testing/FR-305`).
- A change is approved when it is a draft or already approved; an
  approved one still has its proposed contract moved (a replan). A
  `draft` with ticked work is not refused: approval is what that finding
  asks for. Each change is validated alone with `--strict`, the command
  derived from the `validate:` setting, and its proposed contract must
  pass `Gatehouse.OpenSpec.ProposedContract`; a failing change is named
  and left. `--commit` stages the approved change folders whole, so what
  was validated is what is committed.
- `--by orchestrator` (task 1.4) is `by: :orchestrator`, and
  `Gatehouse.OpenSpec.Escalation` reads the escalation list from the
  change's files only: a patch target or a `tasks.md` line naming a
  `principles.md`; a patch to `.gatehouse.exs` or `openspec/config.yaml`,
  or a task line naming `openspec/config.yaml` or a backticked
  `openspec:` key;
  `blast_radius: critical`; a proposed contract resource whose module, or
  whose last segment in backticks, the proposal does not name, and a
  scenario app the proposal does not name as a word. The design and the
  proposal are not scanned, since they discuss the principles without
  editing them. Each test errs toward the person: a task that only reads
  the principles is still refused. A refused change is named with every
  reason, after the validity and proposed contract checks. The trailers
  read `Approved-By: orchestrator`, `Approval-Rule:
  outside-the-escalation-list` and `Person:` from git config, the person
  the orchestrator acts for. The runner may not use it.
- The agent rule of the status check compares each approved change with
  its status at the fork from the base (`Gatehouse.Base.fork/2`); a base
  HEAD shares no commit with finds nothing rather than failing every run.
- No YAML reader of `contract.yaml` existed (the loop and the archive
  checks match lines), so `Gatehouse.OpenSpec.Contract` is that reader;
  the proposed contract check uses it, and other readers should move to it.
- Ids are checked against the change's own deltas, and only full ids
  `tasks.md` names that those deltas hold must be listed, so a task citing
  another capability for context adds nothing.
- The lane drafts were placed by content, not file name: a file holding a
  whole contract (`status:`, `scenarios:`) became `proposed/contract.yaml`
  as written, and a file holding only `scenarios:` entries was appended to
  a copy of the change's `contract.yaml`. Every whole draft for a change
  that has a `contract.yaml` lists all of its entries.
- Once the proposed contract check ran over the tree, each proposed
  contract missing a scenario of its own deltas got that scenario, so
  approving it moves a whole contract. Where no test file was named, the
  path follows the requirement's existing entries or, for a new
  requirement, its subject (`batch_test.exs`, `session_budget_test.exs`,
  `soft_limit_test.exs`, `priority_test.exs`); the lane that writes the
  test may move it.

## Risks / Trade-offs

- **The critical areas lose a person's eyes on the code.** See the trade
  above; the finish checks for `critical` are the compensation, and they
  are configured, so a product can add more.
- **The orchestrator approves without the person.** By the owner's
  decision it may, outside the escalation list. Nothing in the command
  can tell the person's keystroke from the orchestrator's call, so an
  orchestrator that marks its own approval as the person's escapes the
  `--by orchestrator` refusals. The guards are the harness asking before
  each call of a tool that is not pre-approved, the trailers that make
  every approval auditable, and the person's review of results; the
  patch states this gap.
- **This change is a draft with ticked tasks.** Until a person approves
  it, the status check reports `draft` with work ticked; no agent sets
  its status.

## Enforcement

The approve command refuses an agent and a runner actor; the status check
refuses an agent's diff that sets `approved`; the `autonomy:` finding is a
status check finding. The principle text is applied by a person under the
amendment procedure; the agent drafts it here.

## Deferred

- **Printing the spec review on approval** (`verification/FR-1008/S5`,
  the id stays reserved). It read the `review.md` of the spec reviewer,
  which is deferred (`start-a-loop-when-a-change-is-approved`). Build it
  with that reviewer.
- **Standing approval rules for maintenance in the principle.** The
  earlier patch let the runner approve maintenance by a person's rule;
  that draft (`approve-small-work-by-a-standing-rule`) is deferred, so
  the new text says a person approves every change by name and names
  only one standing rule, the plan's. Add the maintenance clause back
  with that draft.

## Open Questions

None.
