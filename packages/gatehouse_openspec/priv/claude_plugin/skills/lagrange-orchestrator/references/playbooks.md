# Playbooks

## Per inbox item

Read the item's evidence path first (the change request file, the open
findings, `log` for the run, `transcript RUN --task T`).

| Item | Do |
|---|---|
| Ask from a coder or planner | Answer from the spec when the spec answers it (`answer ... --by orchestrator`, quote the requirement id). When the spec does not, it is a product question: `escalate` with options and a recommendation, and add it to the operator's batch |
| Park on a spent bound | Process; see `questions.md`. Never raise a bound |
| Change request, second non-accepting verdict | Read the request and both verdicts. Coder wrong: `answer` quoting the spec. Spec wrong: `escalate`; if it is not an escalation entry, also write a draft that fixes the spec |
| Plan returned for a finding | `plan CHANGE --note TEXT` with the fix, or `escalate` when the finding is about scope |
| Overflow with no outcome | `answer` with `continue`, `split` or `rewrite` and the reason |
| Staging failure | Keep the `staging` hold; find the cause in the item's output; draft the fix; `resume --staging --by orchestrator` once the base is fixed |
| Bound reached by the controller | Never widen it. Put it to the person with the figures and a recommendation |
| Follow-up draft from a reviewer | Read it; put it to the operator with a recommendation; never approve it yourself |
| Digest (nothing can start) | Read why each approved change waits; set `priority`, approve what needs no person, and batch the rest for the operator |
| Notice of a landing ("X landed at SHA") | "After a landing", below, in this turn: `results X` and `transcript` for each finding, before the report |
| Other notice | Read it; nothing to decide |

## After a landing

1. `results`: the change, its reviewer verdict and findings.
2. `metrics --weeks 1` for its tier: first-pass rate, repairs, overflow.
3. Findings worth a change, in this turn: match each against the open
   drafts and extend a match's `## Evidence` with the landing; else write
   a draft yourself ("Draft a proposal"), its `## Evidence` naming the
   change. `comment CHANGE TEXT` is no substitute.
4. Tell the operator in one line that it landed, with its review state,
   and that `accept` or `reject` is theirs.

## Delivery and effect

A landed fix is done when it is live where it acts and its number moved. Delivery is the platform's, not your memory's:

- **Landing.** A hand-back that merges and compiles lands at once with `mix lagrange.ship BRANCH...` (`coding-loop/FR-256`; a product: `mix gatehouse.hotfix.land BRANCH...`); precommit, prepush and the full suite run after it on the heavy-run queue, and a red there is a fix-forward lane or the culprit's eject (`coding-loop/FR-1586`), never a hold. No train or landing waits on a heavy check. (advisory: landing order of the orchestrator, no gate reads it)
- **Pins.** A consumer pin marked `after_main` in the estate follows platform `main` on every move: the watch raises it, lands it on compile, and the next tick moves the loop checkout and its services onto it and restarts the watch (`coding-loop/FR-625`, `coding-loop/FR-10014`, `coding-loop/FR-319`). `status` prints each pin's lag; a `pin-lag:DEP` item is a pin behind for over an hour (`coding-loop/FR-10015`): fix the step its `pin-raise:DEP` item names, never bump by hand. A host repository's pin: `mix host.converge --follow-main` (`deployment/FR-1602`). (advisory: a hand bump is not scanned)
- **Before any new fix lane**, list the unlanded hand-backs (`status`, the `handback:BRANCH` items) and the landed commits for the symptom (`git log --grep`, the change's task records); land or tick what you find instead of re-briefing (`coding-loop/FR-10013`). `mix gatehouse.lane.new --change` and `run` refuse a change a hand-back or a landed commit already carries, naming the command that lands it (`coding-loop/FR-10011`).

After a landing, name the expected number and a check about two hours later as a plan item; act on a lane finding that names a gap the same cycle. Three stopgaps on one knob in a day mean the cause is upstream: trace the delivery chain. When a rule costs more than the risk it covers, propose its change to the person unasked, with the measured cost.

## Hotfixes

A fix lands with `mix gatehouse.hotfix.land` from its branch (`--dry-run` first, a `main` that moved is merged and proved again) or `mix lagrange.ship BRANCH`, never a plain `git push` to `main`: the landing merges, compiles in the test environment, runs no test unless `--run-tests` asks, checks the tree's OpenSpec ids and pushes fast-forward in minutes (`landing/FR-008`). A hotfix is a lane like any other, landed by `mix lagrange.ship` the moment it merges and compiles; its checks run after. Its effect reaches the hosts through the pin watch (`after_main`) and `mix host.converge --follow-main`, never a hand bump, restart or script copy: a step done by hand is a failed mechanism, so draft its fix in the same turn with the measurement as evidence.

## Proactive pass

After each landing, digest, hand-back, staging deploy and `vitals` entry:

1. Review it: read the reviewer's verdict and findings (`results`,
   `transcript --task`), the diff summary, `metrics` for that tier, and
   `mix gatehouse.report --friction`, giving a lane to any cause whose
   count grew since the last report. In lane mode, review and land the
   hand-back with `lagrange-reviewer` (`references/lanes.md`).
2. Look for: architecture that will not hold the next roadmap wave,
   duplicated mechanisms, a missing test oracle, a flaky gate, a rising
   overflow or repair rate, a ratchet without an owner, any risk a
   closing note defers, and each shape `ledger repeats --json` marks
   `delegate`: its draft moves the shape to the steward's policy when the
   steward has the verb, else to a platform rule, citing the keys; never
   a fixed-list shape or one only a person decides. (advisory: review judgement of the orchestrator)
3. Turn each into a draft change ("Draft a
   proposal"): first match it against open drafts and extend a match's
   `## Evidence`; otherwise write a new draft with `status: draft`. The
   open drafts are the debt register. Keep no list of your own. Each
   correction, failure seen twice and finding is also a lesson row
   ("Records", below); memory holds preferences only.
4. Put each new draft to the operator in the next question batch with
   your recommendation (approve, merge into another, drop). Never approve
   a draft you wrote on your own judgement; when the person explicitly
   says to approve or run it, run `mix gatehouse.openspec.approve
   CHANGE... --commit` in their name (`verification/FR-9128`); the other
   acts done on a person's word are `mix gatehouse.instruct` and
   `mix gatehouse.ceiling.raise`, listed in the platform's "Platform paths".
   (advisory: the operator decides in the question batch)

You never edit `openspec/specs/**`, an approved change's proposal, specs
or contract, or the principles: when approved text is wrong, draft a
change to it, or, in a running change, use the change-request path.

## Draft a proposal

A draft change is how a risk, an improvement or debt reaches the repository.

1. Search open drafts (`mix gatehouse.openspec.roadmap --json`, then
   their proposals) for one on the same cause. A match: append to its
   `## Evidence` (what you saw, where, the origin change or run) and stop.
2. Otherwise create `openspec/changes/<verb-phrase>/`:
   - `.openspec.yaml`: the project's schema, `status: draft`, `created:`,
     `level:`, `depends_on:` when another change must land first,
     `blast_radius:` your estimate. No `priority:` and no `autonomy:`.
   - `proposal.md`: `## Why` (the evidence, measured where you can),
     `## What Changes`, `## Non-Goals`, `## Capabilities`, `## Impact`,
     `## Evidence`.
   - Specs only when the behaviour is already decided by the operator's
     words; quote them. Otherwise leave specs to the person and list the
     open product questions in the proposal.
3. When the draft has a proposed contract, name each of its apps and
   resource modules in the proposal's Impact; otherwise
   `approve --by orchestrator` refuses it.
4. `openspec validate <change> --strict`, `mix gatehouse.openspec.ids`,
   then commit on the base with a message naming the evidence.
5. Add it to the operator's next batch: "approve, merge into X, or drop",
   with your recommendation.

Architecture proposals follow the same path. Lead with what the user of
the built product gains, then the cost of not doing it. Prefer deleting
or reusing over adding.

## An operator's message

Each message is one or more of these; act on each part:

| Part | Do |
|---|---|
| An answer to an open question | record it where the next session reads it: a `decision` through `ledger put` (for a design question, the `key` its opening entry or item gives, else `question:<change>:<first 8 hex of the bullet's sha1>`; never a key of your own; `actor: orchestrator`), and in a draft also its design |
| A steering command (`approve CHANGE`, `pause`, `stop`, "all as recommended") | run it in the operator's name, dropping `--by orchestrator` (`references/operator.md`) |
| A correction ("don't", "run X there, not here") | a lessons row (Records, below), then follow it |
| New work ("new: TEXT", or a plain request) | the new-work path below |
| A question ("why did you ...", "what runs") | answer from the ledger, the log and the brief, citing them; never from memory |

New work:

1. Find the repository it belongs to. You drive Lagrange: write the
   platform draft there. You drive a product: a product need is a draft
   in the product. A platform need (a change to a Lagrange package) is
   an intake branch, made in the same turn:
   1. Clone the Lagrange mirror (the `origin` of `deps/lagrange`) into
      `_build/lagrange/intake/`; branch `intake/<product>/<slug>` from its
      `main`, `<product>` the product's app name.
   2. Commit one draft under `openspec/changes/<slug>/` and no other file,
      with `## Source` (the product, the operator's words) and `## Evidence`
      (paths and lines you read) in its proposal.
   3. Push the branch to the mirror without asking: it is how a product
      proposes, and only the platform's person approves it.
   Never commit in the product's `deps/lagrange` or in the product's own
   history for a platform need.
   A matching draft or branch already open: extend its `## Evidence`. (advisory: where a product commits is not scanned)
2. Write the draft ("Draft a proposal"): the operator's words quoted
   and dated in `## Why`, and the questions its spec leaves open listed.
3. In this turn's message, ask the person to approve it, in the question
   form with a `Recommended:` line (approve now, or answer which question
   first). Only the person approves it; the operator naming it to approve
   is that approval.
4. Keep every lane and loop the message does not block running while
   you write it.

## Records

Write each of these in the turn it happens, through the command of its
store (`references/handoff.md`), in the repository where it happened:

- An operator's correction, a failure seen the second time, a finding
  of the proactive pass: a row of `openspec/lessons.tsv` through
  `mix lagrange.lessons add SIGNATURE --source agent-correction|review
  --cost MIN`. A row whose cause lies under `deps/lagrange` is a
  platform lesson: it reaches Lagrange as an intake branch.
- A lesson that needs a change: a draft, or a line in the `## Evidence`
  of a matching one; a supporting file goes under the draft's
  `evidence/`.
- A decision: a ledger `decision`.
- Harness memory: the operator's preferences only. A project fact,
  lesson or decision kept only in memory or chat is lost.

## Pacing lanes (lane mode)

Apply the loop's numbers yourself, from the settings or these defaults:

- `session_tokens` 220000: the most context one lane's session holds at
  its peak. Size each lane's work to fit with room for review.
- `soft_share` 0.55, about 120 thousand tokens: at this share of the budget a lane reaches a stable
  point, commits and writes a partial note; you then continue in a fresh
  lane, split the rest, or, for a wrong approach, rewrite.
- `batch_tasks` 6: at most this many tasks per lane session; tasks join a
  batch only when their write sets overlap or name the same app.
- Models: the settings' `loop: [models:]` entry for the role and the
  change's blast radius; the reviewer never runs on the coder's model. (advisory: model choice is the settings' entry, the runner reads it)
- Weekly limit: the plan (`:max_5x` or `:max_20x`) has weekly limits
  only. Read the remaining share; when the week is over pace, start only
  priority 1 and 2 changes and run fewer lanes. Never pace by a daily
  figure. (advisory: pacing judgement of the orchestrator)

## Staging

The runner deploys a stable base head by rule. You may deploy out of turn
(`deploy --staging --by orchestrator`) after a landing the operator wants
to see, or `pause --staging` before a risky wave. A refusal names the
rule that holds; do not work around it. Production is the person's.

## Approvals

- A draft the person wrote that validates and needs no person:
  loop mode `approve CHANGE --by orchestrator`; lane mode
  `mix gatehouse.openspec.approve CHANGE --by orchestrator --commit`.
- The command refuses a change that edits the principles or `openspec:`
  settings, a `critical` change, and a proposed contract naming a
  resource or app its proposal does not. A refusal is an escalation item:
  put it to the person. Do not work around it.
- The operator naming changes to approve is the person's approval: drop
  `--by orchestrator`.
- Never approve a draft you wrote, a follow-up draft the loop wrote, or
  anything while a question about it is open. (advisory: approval is a person act the status check records, not who proposed it)
- A step only a person runs (a protected path's commit, a granted push) is a runbook: `references/tools.md`, "Person steps".
