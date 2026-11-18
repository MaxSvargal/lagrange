## ADDED Requirements

### Requirement: `deployment/FR-408` - a running prepush is never cancelled because main moved

A running prepush run SHALL NOT be cancelled because the mirror's `main` moved, by a start, a landing or any platform command. It SHALL run to its end, and its verdict row SHALL hold `base=<short>`, the newest `main` commit that the commit it proved contains. A start of a branch other than `main` whose sha S2 adds to the sha S1 of a running or queued run of the same repository and branch only merges of `main` commits, so that `git rev-list --no-merges S1..S2 --not <main>` is empty, SHALL NOT cancel or supersede S1, narrowing `deployment/FR-318/S1` and the queued supersede of `deployment/FR-386`. It SHALL queue S2 as the base refresh of S1, print `kept <S1 short>, refresh <id> queued`, and the refresh SHALL be admitted no earlier than the end of S1. A descendant that adds any other commit SHALL still supersede S1 as `deployment/FR-318` and `deployment/FR-386` say, and a person's `--cancel` or `--supersede` SHALL still end any run.

#### Scenario: a merge of main does not cancel the run {#deployment/FR-408/S1}
- **GIVEN** a running run of branch `lane` at sha S1
- **WHEN** the lane merges `main` into S1 as S2 and a start of S2 arrives
- **THEN** S1 runs on and its exit file is never 130, the start prints `kept <S1 short>, refresh <id> queued`, and the run of S2 is admitted only after S1 ends

#### Scenario: a lane commit still supersedes {#deployment/FR-408/S2}
- **GIVEN** the running run of S1 and the queued refresh S2 of S1
- **WHEN** a start arrives for S3, which adds a commit that is not a merge on top of S2
- **THEN** S1 ends with exit 130 and `superseded by <S3 short>`, the refresh S2 is `superseded`, and S3 is the branch's one run

#### Scenario: main moves under a running run {#deployment/FR-408/S3}
- **GIVEN** a running run of `lane` whose commit contains `main` commit M0
- **WHEN** `main` moves to M1 and the run then ends green
- **THEN** its exit file holds 0, its verdict row holds `base=<M0 short>`, and no row names `stale base`

### Requirement: `deployment/FR-409` - a queued run is rebuilt on current main when it is admitted

When the queue admits a run of a branch other than `main` whose sha lacks the mirror's `main` commit M at that moment, `lagrange-prepush` SHALL merge M into the sha in the seat's clone with a merge commit made as the host account, before the derive phase and before any step, and SHALL prove that merge. The run SHALL keep its queue id, branch and lane sha; its run files and its verdict row SHALL name the proved commit (`proved=<short>`) and `base=<M short>`, and `--wait` on its id SHALL return the exit of the proof of the merge. When the merge conflicts, no step SHALL run, the run SHALL end with exit 130 and a verdict row `base conflict` naming every conflicted path, and the seat's clone SHALL hold no merge in progress. A run whose sha contains M, a run of `main` and a `--nightly` run SHALL be proved as they are.

#### Scenario: a queued run behind main proves the merge {#deployment/FR-409/S1}
- **GIVEN** a queued run of `lane` at sha S whose base lacks `main` commit M, which changes another file than S
- **WHEN** a seat frees and the queue admits the run
- **THEN** the seat's clone proves a merge commit whose parents are S and M, the verdict row holds `proved=<merge short>` and `base=<M short>`, and `--wait` on the queue id returns the merge's exit

#### Scenario: a conflicting merge runs no step {#deployment/FR-409/S2}
- **GIVEN** a queued run of `lane` at sha S and `main` commit M that change one line of `lib/a.ex` differently
- **WHEN** the queue admits the run
- **THEN** no step runs, the exit file holds 130, the verdict row reads `base conflict` and names `lib/a.ex`, and `git status` in the seat's clone shows no merge in progress

#### Scenario: a current sha and main are proved as they are {#deployment/FR-409/S3}
- **GIVEN** a queued run of `lane` whose sha contains M, and a queued run of `main`
- **WHEN** the queue admits each
- **THEN** each proves its own sha, no merge commit is made, and each verdict row holds `proved=` equal to its sha

### Requirement: `deployment/FR-410` - the seat clones of a repository share one pass store

Every prepush run of one repository under one host account SHALL read and record its step keys (`testing/FR-1186`) and its test closure passes (`testing/FR-003`) in one store per account and repository, whichever seat's clone runs it. A pass that a run on one seat recorded SHALL be reused by a later run on another seat. The stores of two repositories SHALL stay apart.

#### Scenario: a pass recorded on seat 1 is reused on seat 2 {#deployment/FR-410/S1}
- **GIVEN** `PREPUSH_SEATS=2` and a green run on seat 1 of a commit whose step `docs` has `paths:`
- **WHEN** a run of a merge that leaves the files of `docs` unchanged is admitted on seat 2
- **THEN** the step `docs` is reported as passed earlier on its key and its check does not run

#### Scenario: two repositories keep their passes apart {#deployment/FR-410/S2}
- **GIVEN** two repositories on one host account with a step of one name and the same file contents, and a green run of the first
- **WHEN** a run of the second is admitted
- **THEN** the step runs in the second
