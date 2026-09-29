# Skills: which one, when, and what we retired

107 skills are installed across five sources. They are not 109 methods. They are
about seven method atoms re-instantiated, because three of the sources are
complete delivery systems that each assume they own the whole pipeline.

This file resolves the collisions: **one skill per situation, named**, and it carries
the maintenance control for the three reference skills that remain. It does not restate
the delivery flow ([`axonn`](../../.claude/skills/axonn/SKILL.md) is the index for that)
or the system itself ([`docs/METHODOLOGY.md`](../METHODOLOGY.md)).

## The rule that decides every collision

From `METHODOLOGY.md`: **a constraint in a prompt is a request; a constraint in
the execution path is a control.**

Every plugin skill is a prompt-layer implementation of one stage. This repo's
system is the control layer. So: a skill may fill a stage, and it never owns a
stage boundary. When a skill and a gate say the same thing, the gate is the
source and the skill's paragraph is redundant text.

| Stage | A skill may fill it | The boundary is owned by |
|:---|:---|:---|
| Frame | `openspec-explore`, `architect`, `grilling` | `contract.yaml`, which the agent cannot write; `blast_radius` → `autonomy` |
| Diverge | `arena`, `interrogate`, `why`, `how` | nothing — divergence has no gate, by design |
| Converge | the "lead judgment" step inside those skills | the **named arbiter** in `openspec/questions/`, never a vote average |
| Execute | `openspec-apply-change`, `refactor-generic` | write-permission layers, frozen-path regex, one task per iteration |
| Grade | `review`, `interrogate`, `thermo-nuclear` | T0–T4 in the runner; a read-only verifier that may answer `UNVERIFIABLE` |

## Pick one

### Understanding something that already exists

| Situation | Use | Why this one and not the others |
|:---|:---|:---|
| How does subsystem X work; where should this live | `pstack:how` | Parallel readers then synthesis, plus a Critique Mode that spawns challengers. Nothing in-repo covers walkthroughs. |
| Why was it built this way; what regressed | `pstack:why` | Establishes a code anchor first, then runs one investigator per evidence category (blame, PRs, incidents). The only skill that queries history rather than the tree. |
| Explain it to a person | `pstack:how` then `pstack:why` | Both `teach` skills are thin wrappers over exactly this pair. Skip the wrapper. |

### Deciding

| Situation | Use | Why this one |
|:---|:---|:---|
| Anything about the change is unclear | `openspec-explore` | It is the frame stage the control layer owns. Costs nothing, produces no artifacts, and carries the clarification budget of 3. |
| Code about to cross a function boundary | `pstack:architect` | Phase E scraps the sketch when the architecture turns out wrong. No other design skill has an abandon step, and that is the one that pays. |
| Novel, contested, no precedent | `pstack:arena` | Cross-judge then graft the losers' strong parts into a base. Strictly more than "N attempts, pick one". |
| Plan needs stress-testing before it is written down | `mattpocock:grilling` | The only adversarial **interview**. Everything else here reviews an artifact that already exists. |
| Answer is observable, not arguable | `pstack` playbook `prototype.md` | Named in the METHODOLOGY stoppers table and routed to by `poteto-mode`. Build the throwaway; do not put it to a human as an opinion poll. |
| Decision outlives the session | not a skill — `openspec/questions/` | Named arbiter, options with real tradeoffs, always a recommendation, closed only when `Applied to` names an artifact. |
| The spec itself is at fault, found mid-build | not a skill — `openspec/templates/scr.md` | Name the fault layer and stop. Amending the contract to match what you built is self-grading. |

`pstack:principle-never-block-on-the-human` is right for reversible work and
wrong at `blast_radius: critical`. The stoppers table above is the tiebreak.

### Building

| Situation | Use | Why this one |
|:---|:---|:---|
| Implement an approved change | `openspec-apply-change` | One task per iteration, gates in the runner. |
| A bug you cannot yet reproduce | the **Diagnosis** route in [`METHODOLOGY.md`](../METHODOLOGY.md#when-it-is-stuck), then `mattpocock:diagnosing-bugs` for the long form | Its Phase 1 -- "build a feedback loop", done when one command goes red on *this* bug -- was the strongest single primitive in the corpus and the one thing this repo did not have. It is now a fourth stuck-route, so the rule survives the plugin being uninstalled; the skill keeps what a route cannot carry, the ten ways to construct a loop and the redaction rule. Both TDD skills assume you already have the test. |
| A bug you can reproduce, want it pinned | `pstack:tdd` | Its trigger is honest: only when explicitly asked, or when the local test target is obviously cheap. `mattpocock:tdd` defaults TDD on for all work, which is a claim this repo does not make. |
| Restructure, behavior preserved | `refactor-generic` | The catalogue, plus the abstraction gate and risk tiers. Fires on phrasings you will not think to name ("this file is too big"). |
| A debt programme across many changes | `agentic-refactoring` | Different layer: loop shape and the behavioral lock, not the restructuring itself. Complementary to the row above, not a duplicate. |
| Designing a module's interface | `mattpocock:codebase-design` | Vocabulary only (deep vs shallow, seams, testability). Nothing else in the corpus has it. Read it, do not run it. |

### Grading

| Situation | Use | Why this one |
|:---|:---|:---|
| Grade a diff before it becomes a PR | `review` | Step 4 of the `axonn` flow. Evidence-based, severity-ranked, reports before it edits. |
| High blast radius, or two reviewers disagree | `pstack:interrogate`, after `review` | Model diversity is the one thing `review` cannot supply to itself. Run it second; it is not a replacement. |
| Suspect abstraction rot specifically | `pstack:thermo-nuclear-code-quality-review` | A narrow taste oracle with a stated approval bar. Type it deliberately; never let it fire automatically, because taste in the execution path stops the pipeline on a coin flip. |
| Prove a change is safe beyond its diff | `pstack:blast-radius` | Runs real code to prove the one fact, rather than writing up why it is probably fine. |

### Safety and containment

| Situation | Use | Why this one |
|:---|:---|:---|
| Before any unattended run | `pawl-loop-safety` | Containment: budgets, kill switches, credential rotation, runaway detection. Ships with pawl, not with this repository. |
| Stop destructive git outright | `mattpocock:git-guardrails-claude-code` | It installs hooks. By this repo's own control-not-request rule a hook beats a paragraph. One-time setup, then it is infrastructure, not a skill. |

### Writing

| Situation | Use | Why this one |
|:---|:---|:---|
| Agent-facing prose: SKILL.md, specs, constitution, CLAUDE.md | `mattpocock:writing-for-agents` | The two-loads model and information hierarchy. The only writing skill aimed at an agent reader, which is most of what this repo writes. |
| Cutting AI tells from prose | `pstack:unslop` | Enumerated bans, applies to replies too. |
| Cutting AI tells from code | `pstack:deslop` | Distinct subject from `unslop`. Both stay. |

### Session mechanics

| Situation | Use | Why this one |
|:---|:---|:---|
| Pausing or resuming in-flight work | `pstack` playbooks `pause-safely.md` / `session-pickup.md` | A matched pair that understands branches and worktrees. The two `handoff` skills produce a document and stop there. |
| Merge conflicts | `pstack:fix-merge-conflicts` | Validates build and tests after resolving. The alternative is 14 lines and does not. |
| Watching an open PR to green | `pstack:babysit` (with `fix-ci`, `get-pr-comments`) | Nothing in-repo covers post-PR. |
| What did I ship | `pstack:what-did-i-get-done` | — |

**Sub-agents.** Split work by concurrency, not by the task list. Before
dispatching, ask: does this agent run *at the same time* as another?

- Work that must run in order on shared files (one change's task groups,
  anything editing `app.css` or the kit) goes to ONE implementer, first
  group to last, with one commit per group so review stays granular.
  Never one agent per `tasks.md` group.
- Spawn a separate agent only for real parallelism (disjoint files, or
  its own worktree, e.g. graders that must be red on HEAD), or when
  independence is the point (the verifier is not the author).
- If the next piece of work only starts after the current agent finishes,
  extend that agent's scope instead of starting a new one.
- At most 2-3 agents at once. For a fact one `git grep` finds, none. A
  skill that fans out by design is not its own permission, and neither
  is your own plan.

## Do not use in this repo

MEASURED 2026-09-01, because "prune the plugin" is the obvious reaction and it is
the wrong one: 14 of the 16 skills below come from `mattpocock-skills`, one from
`pstack` (`typescript-best-practices`) and one from `caveman`. Disabling `pstack`
would shed a single banned skill and take about half the recommended set with it.
Disabling `mattpocock-skills` sheds 14 for the price of 5 in use, and nine of
those 14 are already `disable-model-invocation: true` and so cannot fire on their
own. Enablement is per-plugin and all-or-nothing, which is why the control landed
as a path guard instead.

**They stand up a second tracker.** `mattpocock:to-tickets`, `to-spec`,
`wayfinder`, `triage`, `loop-me`, `to-questionnaire`. OpenSpec owns proposals,
tickets, states and open decisions. See [`issue-tracker.md`](issue-tracker.md)
and [`triage-labels.md`](triage-labels.md). `wayfinder`'s fog-of-war ticket is
already the `@fog` task state.

**They write the forbidden structures.** `mattpocock:domain-modeling` and
`grill-with-docs` author `CONTEXT.md` and `docs/adr/`. See
[`domain.md`](domain.md). Note what is *not* banned here: `grill-me` is a
157-byte typed alias for `grilling`, the recommended skill, and `grill-with-docs`
is the same interview with the doc-writing bolted on. Ban the third, keep the
first two.

This pair is also the reason the ban is now a hook.
`.claude/hooks/guard-forbidden-docs.py` refuses a write to `CONTEXT.md`,
`CONTEXT-MAP.md` or `docs/adr/` and names this file in the refusal. Six of the
skills listed in this section ship without `disable-model-invocation`, and
`domain-modeling` is one of them, so it can fire without anyone having read a
word of the routing above. By this file's own opening rule a paragraph forbidding
it was a request; the hook is the control.

**Wrong stack.** `migrate-to-shoehorn`, `setup-ts-deep-modules`,
`typescript-best-practices`, `setup-pre-commit`, `scaffold-exercises`.

**The runner replaced them.** `spec-kit-orchestration` and `spec-kit-artifacts`, both
deleted. They described loop mechanics and the `spec.md` / `plan.md` / `tasks.md` chain
as prompt-layer guidance. Loop control now lives in `.loop/` and the artifact chain is
OpenSpec's, so what they said was either enforced elsewhere or describing a retired
surface — and by this file's own rule, a paragraph restating a gate is redundant text.

**Superseded here.** `mattpocock:code-review` — its spec axis is what
`mix openspec.ash.verify --strict` already does mechanically at T3, and its
standards axis is a subset of `review`. `caveman-review` — an output format, and
caveman mode already governs output.

## Corpus control

Two reference skills remain in this repository's own corpus, plus the three pawl
ships. They overlap in subject matter, so without an owner and a review trigger
they rot the way `AGENTS.md` files rot — drifting from reality while being
followed confidently.

Owner: **@______** · Last reviewed: **2026-09-11**

| Skill | Owns | Trigger |
|:---|:---|:---|
| `pawl-loop-safety` | **Containment** — permissions, budgets, incidents | "What can it reach, what if it goes wrong?" |
| `ai-delivery-management` | **Governance** — blast radius, evidence tiers, flow metrics, adoption | "How do we manage this as a team?" |

`agentic-refactoring` and `refactor-generic` are gone. They shipped in the pawl
plugin, were general craft advice with nothing loop-specific in them, and
Anthropic ships equivalents — two copies of the same advice drift apart while
both look authoritative. Behaviour-preserving change is now covered by whatever
refactoring skill the session already has; the one control that was pawl's to
state, *pin behaviour before refactoring*, is stated in `pawl-loop-orchestration`
itself.

Process and artifacts are no longer skill-owned. "How should this run?" is
`docs/METHODOLOGY.md` and `.loop/`. "What goes in this file?" is
`docs/agents/conventions.md` and the templates.

When two still apply: **the layer being changed wins, not the layer being discussed.**
A conversation about spec quality *in service of* fixing a stuck loop is still a spec
question. And "review my code" is none of the three — that is `review`, from the
Grading table above.

Each topic lives in one file; everywhere else links. A duplicated paragraph disagrees
with itself within two releases. Two evidence bases exist deliberately —
`ai-delivery-management/references/evidence-base.md` carries delivery claims (METR,
DORA, GitClear, Veracode) and must not grow loop-engineering claims back into itself.

Review is tied to events, not the calendar, because nobody does calendar review:

| Event | Review |
|:---|:---|
| A loop incident | `pawl-loop-safety` — did a control exist and fail, or not exist? |
| A loop stalls repeatedly | `.loop/docs/reference/exit-codes.md`, and the SCR route in `METHODOLOGY.md` |
| Model or agent-tool upgrade | `pawl-loop-safety` cost and runaway thresholds |
| Provider pricing change | `.loop/docs/explanation/economics.md` |
| Quarterly | `ai-delivery-management/references/evidence-base.md` — newer editions of annual reports |

Structural principles — author ≠ evaluator, machine-checkable exits, spec
write-protection — are most of the value and have not moved. If you are rewriting those
every release, the principles are wrong, not stale.

**Known debt:** the skills have no evals. Descriptions were written and validated, never
tested for correct triggering. Every table in this file is reasoning, not measurement.

## Cleanup

All five are done. Kept rather than deleted because the reasoning is the audit
trail -- row 1 in particular was executed outside git, where a wrong delete is
unrecoverable, so what was verified before acting is recorded rather than assumed.

| # | Action | Outcome |
|:--|:---|:---|
| 1 | Remove `~/.claude/plugins/cache/temp_local_1787211285201_ooyigo/` -- an orphaned pstack 0.9.x install | done. Verified first, because the target is outside git and a delete there is unrecoverable: 736K, all 48 skill dirs carrying `.orphaned_at`, no reference in any settings JSON, and `diff -rq` against the live install differing *only* by those markers. Live is `pstack-claude/pstack/0.9.10/`, which carries `.in_use` and is the `pstack@pstack-claude` entry in `enabledPlugins`. Moved to the session scratchpad rather than `rm -rf`d. |
| 2 | Delete `spec-kit-orchestration` and `spec-kit-artifacts`, strip their citations from `axonn`, `agent-loop-safety` and `agentic-refactoring`, and absorb the surviving corpus control above | done |
| 3 | Add the feedback-loop-first phase from `diagnosing-bugs` into the repo's bug route, with "a loop that goes red" as its completion criterion | done. Landed as the fourth **Diagnosis** route in `METHODOLOGY.md` -- the other three end at a person, this one ends at a criterion -- plus the first bullet of `axonn`'s "When something is wrong". Still a prompt-layer rule, not a gate: no runner check refuses a fix that arrives without a red loop. |
| 4 | Add a `### Skill routing` pointer to this file in the `CLAUDE.md` `## Agent skills` block | done |
| 5 | Fold `MAINTENANCE.md` into this file so one control covers the whole skill surface | done — see Corpus control |

Two frictions worth naming rather than fixing:

`poteto-mode` charges a context cost against `principle-guard-the-context-window`,
from the same skill. This file used to put that at "roughly 25 `principle-*` skills
in full", which overstated it by about 3x. MEASURED 2026-09-01: the mandate is to
read the Principles *index*, which is inline in poteto-mode's own 16.4KB SKILL.md;
a leaf is read only for a principle you actually apply, and the 21 leaves are
34.8KB in total, so roughly 1.7KB marginal each. Base 16.4KB, not 51KB. Real, and
smaller than the number that was here.

Two routers now exist: `axonn` for the delivery flow, this file for the skill
surface. The third went with `MAINTENANCE.md`. They stay separate because `axonn`
is user-invoked and cheap by design, and pulling this file's tables into it would
charge every `/axonn` for a question most sessions never ask.
