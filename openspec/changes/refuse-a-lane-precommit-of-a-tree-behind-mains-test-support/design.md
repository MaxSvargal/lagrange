## Context

The entry already holds the mirror in the first clone and fetches missing bases (`lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:781-788`),
so the comparison needs one `git log` and no seat.

## Decisions

- **D1. Refuse by default, merge only by row.** A verdict is recorded for a tree (`key="$tree $gate"`, line 796); a run on a merged tree proves a tree the lane does not hold, and `mix gatehouse.lane.push` needs a verdict for the lane's HEAD tree. Refusal costs the lane one merge; a merged run costs a gate and yields no pushable verdict.
- **D2. The row names the files.** What matters differs by product (RESHER: `config/test.exs`, a test helper); a platform list would miss or over-trigger.
- **D3. A refusal names commits, not a count.** The agent needs the commit to read and the merge command.
- **D4. Path filter, not age.** FR-956 already limits by age; here a one-hour-old branch cut just before the fix is refused.

## Evidence

- `lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:763-796`: the bundle read, base check, probe and key; the place for the check.
- `lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2:19-21`: row values reach the entry as `LANE_GATE_*`.
- `lagrange@493844003:openspec/changes/merge-main-into-a-lane-branch-past-its-age-limit/proposal.md:1-25`: the age rule and why it does not see this case.
- Not read: the RESHER rsmem2 commit itself (another repository); its figures come from the lane brief.

## Risks / Trade-offs

- [A gate-relevant list too broad refuses lanes for noise] -> the line names the commits so the row owner can narrow the list.
- [A lane that cannot merge main (conflict) is blocked] -> the refusal names the escape: rebase, or the row's `behind: merge` for one run.
