## Context

A refused commit parks the run with the tree kept and asks for a `subject:` answer or a change (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2549`; the refusal is read back by `refused_commit/1`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3292`). On 2026-11-28 the refusals came from the base: the hook judged the branch against rules and ceilings that main had already moved (`2026-11-28T08:05Z hotfix lgregmem-1128`: "16 Lagrange loop runs waited on hook refusals"). Merging main was the whole answer.

## Decisions

- **D1. Trigger on a moved base, not on the refusal text.** The hook's messages are many and change; whether the base moved since the run's start is a fact the runner has. A refusal on an unmoved base is the run's own and is asked as today.
- **D2. One retry.** Merge, commit once more; a second refusal parks with both reasons, so no loop of retries.
- **D3. Merge, never rebase.** The kept tree's worktree takes a merge commit of the base, the same shape as `coding-loop/FR-956` and `FR-364`.
- **D4. Loop id lookup is a fallback.** A run id still wins; only an id that names no run is tried as a loop id, then as a change name.

## Evidence

- decisions-tail.tsv `2026-11-28T08:22Z` and `2026-11-28T09:20Z` (proposal.md); lg-answers-1.sh in the input (two fixed texts, 11 runs).
- `packages/lagrange_loop/lib/lagrange/loop/decide.ex:193`: the lookup by run id only.

## Risks / Trade-offs

- [A base merge that hides a real refusal] -> the hook runs again on the merged tree; only its pass resumes the run.

## Open questions

- The 09:20Z batch also answered runs with "do the prerequisite task first" (approved `coding-loop/FR-766`), "after-landing steps unticked" and "missing_machine for product checkouts". The last two need their ask texts read before a rule is written; this draft does not cover them (recommended: a follow-up once a lane reads those asks in the store).
