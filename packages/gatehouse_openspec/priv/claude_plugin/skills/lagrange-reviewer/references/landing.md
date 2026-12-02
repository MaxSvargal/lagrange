# Landing a lane the way the runner lands a change

The loop's runner lands a change in a fixed order: an archive commit on
the change's branch, a rebase on the base, the finish gate, one merge
commit naming the change, a compare-and-swap of the base, the verdict
record entry for the merged tree, and a review note. Lane mode does the
same with the same commands, so switching to the runner changes nothing
a reviewer reads. The only field that differs is `"driver": "lane"`.

Placeholders: `BASE` is the absolute path of the checkout holding the
base branch, `BASE_BRANCH` its name, `LANE` the lane worktree's
absolute path, `BRANCH` the lane's branch, `CHANGE` the change's name,
`NOTE` a file in a scratch directory. Run each block's lines as
separate commands, in order; stop at the first that fails. Never chain
a commit with another command.

## 1. Archive on the lane's branch

```sh
(cd LANE && openspec archive CHANGE --yes)
(cd LANE && mix gatehouse.openspec.archive_index --write)
(cd LANE && GATEHOUSE_ACTOR=runner mix gatehouse.openspec.lock --write)
git -C LANE add -A openspec
GATEHOUSE_ACTOR=runner git -C LANE commit -m "Archive CHANGE"
```

The index write puts the archived change's `INDEX.tsv` row in the archive
commit (`verification/FR-1291`).

When `openspec archive` refuses, send the refusal back to the lane as a
finding; nothing lands.

## 2. Rebase on the base

```sh
git -C LANE rebase BASE_BRANCH
```

A conflict: `git -C LANE rebase --abort`, then send the conflicting
files back to the lane.

## 3. Finish gate and verdict record

```sh
(cd LANE && mix gatehouse.handback)
(cd LANE && mix prepush)
```

Both green, or nothing lands. Several finished lanes land together
with one `mix lagrange.land BRANCH... --name NAME` instead, which runs
the trial merge and one prepush for all of them. `mix gatehouse.handback` records the
verdict under the merged tree's hash; the rebased head's tree is the
tree the merge commit will carry.

## 4. Merge and swap

```sh
git -C BASE merge-base --is-ancestor BASE_BRANCH BRANCH
GATEHOUSE_ACTOR=runner git -C BASE merge --no-ff -m "Land CHANGE" BRANCH
```

The first command fails when the base moved after the rebase: go back
to step 2. The merge commit's tree must equal the graded head's tree:

```sh
git -C BASE rev-parse HEAD^{tree} BRANCH^{tree}
```

The two lines must match. If they do not, reset nothing yourself:
report it to the orchestrator.

## 5. Review note

Write `NOTE` with the review record's fields:

```json
{
  "change": "CHANGE",
  "merge": "<merge sha>",
  "tree": "<merge tree hash>",
  "blast_radius": "<from the change's metadata>",
  "verdict": "pass",
  "findings": [],
  "decisions": [],
  "verdict_record": "present",
  "driver": "lane"
}
```

```sh
GATEHOUSE_ACTOR=runner git -C BASE notes --ref loop-review add -F NOTE HEAD
```

## 6. Clean up

Read the lane's report first, so its notes reach the review record and
the landing queue before the worktree goes:

```sh
(cd BASE && mix gatehouse.lane.report LANE --json)
```

Then remove the lane with the one command that never loses work. It
removes the worktree and the branch only once the branch is on the local
`origin/main`, refuses with the commits or uncommitted paths it found
otherwise, and never forces:

```sh
(cd BASE && mix gatehouse.lane.done LANE --branch BRANCH)
(cd BASE && mix gatehouse.lanes.prune)
```

A refusal because `origin/main` lacks the landing is expected until the
person pushes; run it again after the push. Never remove a worktree with
git directly.

Never push. A push is the person's act, asked for in their own message.
