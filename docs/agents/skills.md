# Skills: which one, when, and what we retired

Read this when choosing a skill or deciding whether to spawn a sub-agent.
Over a hundred installed skills are about seven method atoms, because three
sources each assume they own the whole pipeline. This file names one skill
per situation. The delivery flow is [`axonn`](../../.claude/skills/axonn/SKILL.md);
the system is [`docs/METHODOLOGY.md`](../METHODOLOGY.md).

## The rule that decides every collision

**A constraint in a prompt is a request; a constraint in the execution path
is a control** (`METHODOLOGY.md`).

A skill may fill a stage, and it never owns a stage boundary. When a skill
and a gate say the same thing, the gate is the source. (unenforced)

| Stage | A skill may fill it | The boundary is owned by |
|:---|:---|:---|
| Frame | `openspec-explore`, `architect`, `grilling` | `contract.yaml`, which the agent cannot write; `blast_radius` → `autonomy` |
| Diverge | `arena`, `interrogate`, `why`, `how` | nothing — divergence has no gate, by design |
| Converge | the "lead judgment" step inside those skills | the **named arbiter** in `openspec/questions/`, never a vote average |
| Execute | `openspec-apply-change` | write-permission layers, frozen-path regex, one task per iteration |
| Grade | `code-review`, `interrogate`, `thermo-nuclear` | T0–T4 in the runner; a read-only verifier that may answer `UNVERIFIABLE` |

## Pick one

| Situation | Use |
|:---|:---|
| How does subsystem X work; where should this live | `pstack:how` |
| Why was it built this way; what regressed | `pstack:why` |
| Explain it to a person | `pstack:how` then `pstack:why` |
| Anything about the change is unclear | `openspec-explore` (carries the clarification budget of 3) |
| Code about to cross a function boundary | `pstack:architect` |
| Novel, contested, no precedent | `pstack:arena` |
| Plan needs stress-testing before it is written down | `mattpocock:grilling` |
| Answer is observable, not arguable | `pstack` playbook `prototype.md`: build the throwaway |
| Decision outlives the session | `openspec/questions/`: named arbiter, options, a recommendation |
| The spec itself is at fault, found mid-build | `packages/gatehouse_openspec/priv/openspec/templates/scr.md`: name the fault layer and stop |
| Implement an approved change | `openspec-apply-change` |
| A bug you cannot yet reproduce | the **Diagnosis** route in [`METHODOLOGY.md`](../METHODOLOGY.md#when-it-is-stuck), then `mattpocock:diagnosing-bugs` |
| A bug you can reproduce, want it pinned | `pstack:tdd` |
| Restructure, behavior preserved | `simplify`, then `code-review` |
| Designing a module's interface | `mattpocock:codebase-design` (read it, do not run it) |
| Grade a diff before it becomes a PR | `code-review` |
| High blast radius, or two reviewers disagree | `pstack:interrogate`, after `code-review` |
| Suspect abstraction rot specifically | `pstack:thermo-nuclear-code-quality-review`, typed deliberately |
| Prove a change is safe beyond its diff | `pstack:blast-radius` |
| Before any unattended run | `pawl-loop-safety` (ships with pawl) |
| Stop destructive git outright | `mattpocock:git-guardrails-claude-code` (installs hooks) |
| Agent-facing prose: SKILL.md, specs, CLAUDE.md | `mattpocock:writing-for-agents` |
| Cutting AI tells from prose / from code | `pstack:unslop` / `pstack:deslop` |
| Pausing or resuming in-flight work | `pstack` playbooks `pause-safely.md` / `session-pickup.md` |
| Merge conflicts | `pstack:fix-merge-conflicts` |
| Watching an open PR to green | `pstack:babysit` (with `fix-ci`, `get-pr-comments`) |
| What did I ship | `pstack:what-did-i-get-done` |

`pstack:principle-never-block-on-the-human` is right for reversible work and
wrong at `blast_radius: critical`; the METHODOLOGY stoppers table is the
tiebreak. (unenforced)

## Sub-agents

Split work by concurrency, not by the task list.

- Work that runs in order on shared files (one change's task groups,
  anything editing `app.css` or the kit) goes to ONE implementer, first
  group to last, one commit per group.
- Spawn a separate agent only for real parallelism (disjoint files, or its own
  worktree for graders red on HEAD), or when independence is the point (the
  verifier is not the author).
- If the next piece of work starts only after the current agent finishes,
  extend that agent's scope.
- At most two agents at once (`openspec/config.yaml`'s `apply`); only the
  user asking for parallel work lifts it. A skill that fans out by design is
  not its own permission.
- Default to doing the work yourself. A lane costs about 200k tokens and an
  hour (MEASURED 2026-10-06); on a loaded machine parallel lanes add test
  load rather than overlap it.
- An agent near its context limit is resumed with a message, so it compacts
  and keeps what it learned. Spawn a replacement only when the resume fails or
  the agent stops making progress. Working on at a near-full context costs the
  most, because every tool call re-reads it. A fresh agent pays 30–60k tokens
  to re-read briefs, docs and code, and needs a WIP record and a list of what
  remains. After a resume, check the branch before acting on a completion
  notice: it can be stale, and two writers on one branch is the failure to
  avoid.

## Retired in this repo

- **A second tracker**: `mattpocock:to-tickets`, `to-spec`, `wayfinder`,
  `triage`, `loop-me`, `to-questionnaire`. OpenSpec owns proposals, tickets,
  states and decisions ([`issue-tracker.md`](issue-tracker.md),
  [`triage-labels.md`](triage-labels.md)).
- **Forbidden structures**: `mattpocock:domain-modeling` and
  `grill-with-docs` author `CONTEXT.md` and `docs/adr/` ([`domain.md`](domain.md)).
  `.claude/hooks/guard-forbidden-docs.py` refuses those writes. `grill-me`
  and `grilling` stay.
- **Wrong stack**: `migrate-to-shoehorn`, `setup-ts-deep-modules`,
  `typescript-best-practices`, `setup-pre-commit`, `scaffold-exercises`.
- **Replaced by the runner**: `spec-kit-orchestration` and
  `spec-kit-artifacts`, deleted; loop control is `.loop/`, the artifact
  chain is OpenSpec's.
- **Superseded**: `mattpocock:code-review` (by `mix openspec.ash.verify
  --strict` and the built-in `code-review`), `caveman-review`.

Plugins are enabled all-or-nothing, so the ban is a path guard, not an
uninstall.

**Caveman is typed, off by default.** It trims the replies a person reads, a
small share of a session's tokens beside the context re-read every turn. Turn
it on for long runs and status updates; commit messages, OpenSpec artifacts,
sub-agent briefs and files stay in full prose: agents and people read them in
full.

## Corpus control

Owner: **@MaxSvargal** · Last reviewed: **2026-09-11**

| Skill | Owns | Trigger |
|:---|:---|:---|
| `pawl-loop-safety` | **Containment** — permissions, budgets, incidents | "What can it reach, what if it goes wrong?" |
| `ai-delivery-management` | **Governance** — blast radius, evidence tiers, flow metrics, adoption | "How do we manage this as a team?" |

Process is `docs/METHODOLOGY.md` and `.loop/`; artifacts are
`docs/agents/conventions.md` and the templates. When two apply, the layer
being changed wins.

Each topic lives in one file; everywhere else links.
`ai-delivery-management/references/evidence-base.md` carries delivery claims
only, not loop-engineering claims.

| Event | Review |
|:---|:---|
| A loop incident | `pawl-loop-safety` — did a control exist and fail, or not exist? |
| A loop stalls repeatedly | `pawl:docs/reference/exit-codes.md`, and the SCR route in `METHODOLOGY.md` |
| Model or agent-tool upgrade | `pawl-loop-safety` cost and runaway thresholds |
| Provider pricing change | `pawl:docs/explanation/economics.md` |
| Quarterly | `ai-delivery-management/references/evidence-base.md` — newer editions of annual reports |

**Known debt:** the skills have no evals; their triggering is untested. Every
table here is reasoning, not measurement.
