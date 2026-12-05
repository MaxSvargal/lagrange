## ADDED Requirements

### Requirement: `coding-loop/FR-2049` - a moved base is answered once per base commit

When the runner settles a base-conflict ask with a merge under
`base_moved: :merge`, it SHALL record the base commit it read on the
`settled` event. It SHALL NOT answer a base-conflict ask of the same
change and task again while the base commit is the one of an earlier
answer: the run SHALL keep its ask, and the runner SHALL open or update
one alert naming the change, the task, the base commit, the conflicted
paths and the outcome of the answered turn. A later base commit SHALL
allow one more answer.

#### Scenario: a repeated ask on the same base commit is not answered {#coding-loop/FR-2049/S1}
- **GIVEN** `base_moved: :merge`, a run parked on a base conflict in `lib/app.ex` on base commit A, and the runner's settle answering it once
- **WHEN** the run parks on the same ask on base commit A and the runner settles again
- **THEN** the second pass records no answer, the run keeps its ask, and one open alert names the change, the task, A and `lib/app.ex`

#### Scenario: a new base commit allows one more answer {#coding-loop/FR-2049/S2}
- **GIVEN** the state at the end of S1
- **WHEN** the base moves to commit B, the run parks on the conflict again and the runner settles twice
- **THEN** the first pass answers with a merge and records B, and the second pass records no answer

#### Scenario: a derived-files retry is not counted as a merge answer {#coding-loop/FR-2049/S3}
- **GIVEN** a run parked on a base conflict in `mix.lock` only, whose derived retry of `coding-loop/FR-1929` is spent
- **WHEN** the runner settles under `base_moved: :merge`
- **THEN** it answers with one merge, as `coding-loop/FR-1929/S1` says
