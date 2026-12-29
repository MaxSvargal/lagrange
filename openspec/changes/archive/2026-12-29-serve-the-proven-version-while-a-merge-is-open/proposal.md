## Why

On 2026-11-18 a build of `prilozhenie-raspisaniya-3-e7a24d` on Axonn production merged
`refs/lagrange/generated` into its workspace and hit a conflict in
`lib/app_web/controllers/page_html/home.html.heex`. `Repository.Merge.merge/2` leaves the conflict
in the tree on purpose (`design/FR-177/S3`, `packages/lagrange_storage/lib/lagrange/storage/repository/merge.ex:59`), so the markers stayed in the file. The next start compiled
that tree, the HEEx compile failed (`{:app_would_not_start, 65}`), the sandbox record went to
`failed` and the published site answered 503 for nineteen days. Its `site.down` alert fired on
2026-11-19 and nobody resolved the merge. It came back on 2026-12-07 only after an operator ran
`git merge --abort` in the workspace and started the sandbox by hand.

So the person's live site breaks because a merge is still open, even though the platform already
records the last good version of every environment (`sandbox/FR-248`, `packages/lagrange_hosting/lib/lagrange/hosting/proven_version.ex:16`).

## What Changes

- A start or restart of an environment whose workspace has a merge in progress whose files still hold
  markers (`Merge.merging?/1` and the marker test `ProvenVersion` already uses) runs the environment's
  proven commit. It does not compile the working tree. The conflict stays in the tree for the
  person to resolve, as `design/FR-177/S3` requires.
- The person sees that the site serves the proven version while the merge is open, with a way to
  the conflicted files.
- When a sandbox record goes to `failed`, its `site.down` alert names the failure and is rechecked
  on the next start, so it does not fire forever on a record nobody restarts.

## Non-Goals

- Resolving conflicts automatically: `design/FR-007/S3` forbids a resolution that silently discards
  a side.
- Changing the merge itself (`Repository.Merge`).

## Consumers

- Axonn: its published sites, through `packages/lagrange_hosting/lib/lagrange/hosting/lifecycle.ex`.

Generic: every product that hosts tenant environments starts them through
the same lifecycle, so Reelsberry's hosted apps get the same behaviour; the
change names no product concept.
Cost: one lifecycle path that starts the last proven version while a
merge is open.
Escape hatch: an operator still resolves the merge in the workspace by hand.
