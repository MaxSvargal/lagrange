## ADDED Requirements

### Requirement: `testing/FR-1403` - a push to main refuses a tree whose ids or statuses fail

For each commit a push updates `refs/heads/main` or `refs/heads/master`
to, the `pre-push` hook SHALL, after the read of `testing/FR-1190`
succeeds, run `mix gatehouse.openspec.tree_check SHA`. That task SHALL
load the `openspec/` tree of commit SHA from the repository's objects,
not from the working tree, and run on it the whole-tree checks of
`mix gatehouse.openspec.ids` and `mix gatehouse.openspec.status`,
without `--fix`. It SHALL print each finding as those tasks print it and
exit non-zero on any finding, whatever pass `mix prepush` recorded or
imported for that tree. It SHALL change no file and write no pass. A
push of other refs SHALL keep `testing/FR-1190` unchanged.

#### Scenario: a collision on the pushed tree is refused {#testing/FR-1403/S1}
- **GIVEN** a fixture repository whose commit C holds two changes that both ADD `x/FR-1`, and a recorded prepush pass for C's tree
- **WHEN** `main` is pushed to C
- **THEN** the hook prints the collision of `x/FR-1` naming both changes, the push is refused, and the remote's `main` is unchanged

#### Scenario: a draft with a ticked task is refused {#testing/FR-1403/S2}
- **GIVEN** a commit whose change `d` has `status: draft` and a ticked task, and a recorded pass for its tree
- **WHEN** `main` is pushed to it
- **THEN** the hook prints the status finding for `d` and the push is refused

#### Scenario: the pushed commit is read, not the working tree {#testing/FR-1403/S3}
- **GIVEN** a clean commit C with a recorded pass, and a working tree with an uncommitted change that adds a colliding id
- **WHEN** `main` is pushed to C
- **THEN** the push succeeds and no finding is printed

#### Scenario: an imported pass does not excuse the tree {#testing/FR-1403/S4}
- **GIVEN** commit C with the collision of S1 and a pass for its tree imported from another host
- **WHEN** `main` is pushed to C
- **THEN** the push is refused as in S1
