## Context

The hand practice of the night was two fixed briefs. Merge: merge origin/main, keep both sides, compile, run `affected` on 178, push. Fix: read the failed steps block, fix the cause, run `affected` on 178, push. Both ended with a hand supersede and requeue.

## Decisions

- **D1. Two templates, fixed text.** Kind `merge` and kind `fix`, stored as files under the platform's priv; the only variable parts are the conflict list or failed-steps block, the branch, the head and the base.
- **D2. One lane per entry.** The queue records the lane against the entry; a second hold of the same entry while its lane runs starts nothing.
- **D3. The model is a setting.** `land: [held_lane_model:]` names it; the queue never picks by itself.
- **D4. The account window applies.** The start goes through the same lane starter and window check as `coding-loop/FR-904`; a closed window leaves the entry held and the alert timer running.
- **D5. Requeue with approvals.** On DONE the entry goes back with its `approve` and `rehearse` options, the new head, and the held row superseded, as the hand did.
- **D6. Alert, not silence.** A failed lane or a hold older than 30 minutes opens one item `held:ENTRY`.

## Evidence

- `~/orch/trainq/events.log:2821`: CONFLICT of `lane/lgwastereport-1128` in train176-1129; `:3037`: SUPERSEDED-HAND of lgtaskpack after the lgtaskfix lane.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:141`: `hold/3` has kinds branch, commit, change and text; no follow-up.

## Risks / Trade-offs

- [A fix lane that weakens a check] -> the lane protocol forbids it and the train proves the requeued entry like any other.
- [Lane cost] -> one lane per entry and the account window.

## Open questions

- Should FR-1888 replace FR-1624's merge lane (recommended: merge them at build time, keep the template here)?
