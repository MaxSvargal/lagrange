## Context

`Gatehouse.OpenSpec.Land.Train.form/3` merges each entry in turn and holds the ones that conflict, with the paths (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:113`, `:148`). The hand practice that followed, read from 22 decisions, was always the same: merge main into the lane branch, keep both sides, prove it on the check host, push, requeue, supersede the old entry.

## Decisions

- **D1. Drivers first, in the lander.** Most hand merges were bookkeeping files (INDEX.tsv, rehearsal.txt, ceilings, ids.tsv) a driver resolves; the lander tries those at once, so a lane starts only for code.
- **D2. Merge into the entry's branch, never a new name.** The merge commit descends from the entry's head, so the push is a fast-forward of the same branch and the queue entry keeps its options (approve, rehearse, priority). Decision `2026-11-27T05:17:08Z rs08k-1127` moved work to a new branch to avoid rewriting a queued entry; a fast-forward merge rewrites nothing.
- **D3. Through the commit hook.** The merge commit is made in a worktree so the repository's hook runs; a refused commit leaves the entry held with the hook's reason.
- **D4. One lane per group.** Entries sharing a conflicting path go to one lane (decision `2026-11-28T08:23Z`, "one agent for merge conflicts"); entries with disjoint paths get a lane each, at most `land: [conflict_lanes:]` (2) at once.
- **D5. The lane's result is accepted by ancestry.** The pushed head must descend from both the entry's held head and the base the lane started from; otherwise the item opens with the reason.

## Evidence

- decisions-tail.tsv lines named in proposal.md, and `2026-11-27T23:21:34Z wave2m` ("lane wave2m-1127 merges main, keeps both, affected on 178, pushes; I requeue the held conflict entry after").
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:141`: `hold/3` records a hold of kind branch, commit, change or text; a conflict hold is text only and has no follow-up.

## Risks / Trade-offs

- [A driver merge that is wrong in meaning] -> the requeued entry is proven by its train like any other; a red holds it as before.
- [Lane cost] -> one lane per group and the cap of D4.

## Open questions

- Should the resolver lane also run the entry's focused tests on the check host before pushing (recommended: yes, the brief asks for it, as the hand briefs did)?
