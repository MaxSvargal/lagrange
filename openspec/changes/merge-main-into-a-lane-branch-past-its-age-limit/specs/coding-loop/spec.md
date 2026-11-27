## ADDED Requirements

### Requirement: `coding-loop/FR-956` - a lane branch past its age limit merges main before it is pushed or queued

Before `mix gatehouse.lane.push` pushes a lane branch, and before the lander queues one, it SHALL compare the branch with the remote's `main`: when their merge base is older than `max_age_h` hours (default 24) or the branch is more than `max_behind` commits behind (default 300), read from the `lane:` section of `.gatehouse.exs`, it SHALL merge `main` into the branch. A clean merge SHALL be committed as a merge commit through the commit gate and pushed with the branch; a conflict SHALL refuse the push or the entry, naming the conflicting paths, and leave the branch as it was. It SHALL NOT rebase the branch or push with force.

#### Scenario: an old branch takes main before its push {#coding-loop/FR-956/S1}
- **GIVEN** a lane branch whose merge base is 30 hours old and that merges with `main` without conflict
- **WHEN** `mix gatehouse.lane.push` runs
- **THEN** the pushed head is a merge commit whose parents are the old head and the remote's `main`, and no force push happened

#### Scenario: a conflict refuses and names the paths {#coding-loop/FR-956/S2}
- **GIVEN** a lane branch 400 commits behind `main` whose merge conflicts in `a.ex`
- **WHEN** the lander is asked to queue it
- **THEN** nothing is queued, the refusal names `a.ex`, and the branch head is unchanged

#### Scenario: a young branch is pushed as it is {#coding-loop/FR-956/S3}
- **GIVEN** a lane branch two hours and ten commits behind `main`
- **WHEN** `mix gatehouse.lane.push` runs
- **THEN** the pushed head is the branch head
