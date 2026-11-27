## 1. Engine

- [x] 1.1 Forgive the rounds counted before a stop when a person resumes the step; verify `engine/FR-561/S3`; oracle: a resume that keeps the stage's input unchanged fails S3.
  Fault-injection: `Pause.carry/3` dropped `Pipeline.resumed_bound/2`.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/resume_fresh_bound_test.exs` S3 "the rounds spent before the stop are forgiven" (1 of 2 failed: `forgiven_rounds` was nil).

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`.
