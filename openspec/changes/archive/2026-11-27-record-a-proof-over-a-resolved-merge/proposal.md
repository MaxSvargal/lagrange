## Why

On 2026-11-27 Axonn's production run `01a21daf-7c0b-7400-8674-edc9075829ce` passed its proof twice while the workspace was still in the merge the materializer had started; the coder had resolved every conflict but nothing had concluded the merge. `Lagrange.Hosting.ProvenVersion` checkpointed, got `{:merge_in_progress, paths}`, logged a warning and recorded nothing. The merge was concluded a minute later by a save, no proof ran after it, and the person's "Publish" answered that nothing was ready.

## What Changes

- A proof that passes over a merge in progress whose conflicted files hold no conflict marker concludes the merge and records the version (`sandbox/FR-346`). A merge with a marker left stays in progress and records nothing, as before.

## Impact

- `Lagrange.Hosting.ProvenVersion`.
