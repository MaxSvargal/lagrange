## Context

`Gatehouse.Base.fork/2` is the one place every diff check takes its
starting commit (`verification/FR-1003`). See proposal.md, "Why", for the
two false positives.

## Decisions

### D1. A merge in progress forks from HEAD and `MERGE_HEAD` together

`git merge-base REF HEAD MERGE_HEAD` is the merge base of REF and a
hypothetical commit whose parents are HEAD and `MERGE_HEAD`: the commit the
fork becomes once the merge is committed. So the uncommitted merge and the
merge commit see the same diff. When `MERGE_HEAD` is in the base, its
commits drop out; when it is another branch, its commits stay the work's,
since the base does not hold them.

The agent's hunk at a merge is a hunk of the diff from that fork to the
working tree. For a merge of the base, that is the diff from the base's
side: a test file equal to the base's side is no change, and a hunk that
differs from it counts whether it came from the lane's own commits or
from the resolution. Alternative: count only hunks that differ from both
parents (rejected: it drops the lane's own earlier assertion removals at
the merge, which every other lane commit still counts). Alternative: a
merge-only rule inside `test_integrity` (rejected: `readonly`,
`task_ledger` and `source_rules` read the same fork and see the same
false positive).

### D2. With an upstream, the nearer fork wins

`fork/2` computes the fork from REF and the fork from `REF@{upstream}` and
takes the upstream's when it descends from REF's
(`git merge-base --is-ancestor`). Commits on either side that HEAD
already holds are then never the work's. This keeps today's case (REF
behind its upstream: the upstream's fork descends from REF's) and adds
the diverged case. When neither descends from the other, REF's fork
stays, as today when the upstream does not contain REF. `--base REF`
still names REF; only the fork moves.

### D3. The approval check trusts no commit marker

The asked fix was to compare an agent's status with the status at the
lane's last approval commit made by the orchestrator or a person. What
marks such a commit today, and whether an agent session can write it:

| Marker | Written by | An agent can forge it |
|---|---|---|
| `Approved-By:`, `Approval-Rule:`, `Person:` trailers | `Gatehouse.OpenSpec.Approve.commit/5` | yes: `git commit -m` with the same text; `.githooks/commit-msg` checks layout and language only |
| the approve command's actor refusal | `GATEHOUSE_ACTOR` | yes: `actor-env.sh` prefixes `export GATEHOUSE_ACTOR=agent;`, and the rest of the command can reset it |
| commit author and committer | git config | yes: one OS user, one git identity |
| verdict and event rows under the git common dir | gate runs | yes: plain files the session can write |

Every marker is forgeable, so trusting one would let an agent's own
approval through, which `verification/FR-1009` exists to refuse. The
check keeps reading the base only, and `verification/FR-1177/S1` pins it.
Ways a person can end the lane case without that hole:

- Approve where the agent cannot write: the approval commit lands on the
  base first (the land flow), and the lane merges the base; D1 and D2
  then keep it out of the lane's diff. Works today.
- Sign approval commits with a key the session cannot use (a hardware or
  touch-required SSH key), and have the check accept a status from a
  commit `git verify-commit` passes against an allowed-signers file on
  the base. A security decision, and new setup on every host.
- Run the lane's gate as the orchestrator (`GATEHOUSE_ACTOR` unset),
  which reports the finding instead of refusing.

## Risks / Trade-offs

- [A lane merges a branch other than the base] → its commits stay the
  work's, as D1 says, so nothing is laundered through the merge.
- [A diverged local `main`'s own commits] → still excluded when HEAD holds
  them, since REF's fork is the nearer one then.

## Reuse record

- `git merge-base` with three commits: adopted for D1; it is git's own
  definition of the post-merge fork.
- `git merge-base --is-ancestor`: adopted for D2; `fork/2` already used it.
- `Gatehouse.GitFixture` and `Gatehouse.OpenSpec.TreeFixture`: adopted
  for the tests.
- The approve command's commit trailers as an approval proof: not
  adopted (D3).
- A per-file comparison with `MERGE_HEAD` inside
  `Gatehouse.SourceRules.TestIntegrity`: not adopted (D1).
