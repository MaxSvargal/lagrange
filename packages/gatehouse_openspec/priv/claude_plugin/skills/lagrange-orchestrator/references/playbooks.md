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
| Notice | Read it; nothing to decide |

## After a landing

1. `results`: the change, its reviewer verdict and findings.
2. `metrics --weeks 1` for its tier: first-pass rate, repairs, overflow.
3. Findings worth a change: `comment CHANGE TEXT` (it becomes a
   follow-up draft) or write a draft yourself when the finding spans
   changes.
4. Tell the operator in one line that it landed, with its review state,
   and that `accept` or `reject` is theirs.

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
   then commit on the base with a message naming the evidence. English only.
5. Add it to the operator's next batch: "approve, merge into X, or drop",
   with your recommendation.

Architecture proposals follow the same path. Lead with what the user of
the built product gains, then the cost of not doing it. Prefer deleting
or reusing over adding.

## Pacing lanes (lane mode)

Apply the loop's numbers yourself, from the settings or these defaults:

- `session_tokens` 220000: the most context one lane's session holds at
  its peak. Size each lane's work to fit with room for review.
- `soft_share` 0.8: at this share of the budget a lane reaches a stable
  point, commits and writes a partial note; you then continue in a fresh
  lane, split the rest, or, for a wrong approach, rewrite.
- `batch_tasks` 6: at most this many tasks per lane session; tasks join a
  batch only when their write sets overlap or name the same app.
- Models: the settings' `loop: [models:]` entry for the role and the
  change's blast radius; the reviewer never runs on the coder's model.
- Weekly limit: the plan (`:max_5x` or `:max_20x`) has weekly limits
  only. Read the remaining share; when the week is over pace, start only
  priority 1 and 2 changes and run fewer lanes. Never pace by a daily
  figure.

## Staging

The runner deploys a stable base head by rule. You may deploy out of turn
(`deploy --staging --by orchestrator`) after a landing the operator wants
to see, or `pause --staging` before a risky wave. A refusal names the
rule that holds; do not work around it. Production is the person's.
