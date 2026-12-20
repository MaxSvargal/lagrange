# Tasks

Owner order 2026-12-18 (lane lgland-1218): the RESHER loop does work and never lands it; see proposal.md for the measurements.

## 1. Land a finished change on its precommit

- [x] 1.1 The runner runs the radius's `finish:` commands after `landed` or `land_queued`, recording a red one as a `finish_commands` event, never a repair in front of the landing. Verify `coding-loop/FR-10172/S1`, `coding-loop/FR-020/S3` and `coding-loop/FR-005/S3`: `mix test test/lagrange/loop/finish_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1252 -- set the finish's first step back to the finish commands in front of the reviewer
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_test.exs:176 -- a failing finish command runs after the landing
- [x] 1.2 Each unit the watch starts reads the row's env file `LAGRANGE_LOOP_ROW_ENV` names after `loop.env`, and the role's drop-in sets that variable. Verify `coding-loop/FR-10173/S1` and `deployment/FR-301/S1`: `mix test test/lagrange/loop/watch_row_env_test.exs` in packages/lagrange_loop and `mix test test/loop_repo_env_test.exs` in packages/lagrange_host green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:3410 -- dropped the row's file from the unit's env files
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_row_env_test.exs:29 -- a run unit sees a key of the row's env file
- [x] 1.3 The watch marks the `orphaned` event of a loop it ended (lapsed key, stopped unit) `harness: true`, the reap carries it, and the orphan rule's answers to such reaps spend no resume. Verify `coding-loop/FR-10174/S1` and `coding-loop/FR-301/S2`: `mix test test/lagrange/loop/watch_orphan_resume_test.exs test/lagrange/loop/lease_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/reap.ex:206 -- counted every rule answer again, harness reaps included
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_orphan_resume_test.exs:308 -- a stop the watch made spends none of the run's resumes
- [x] 1.4 A converged task the run does not follow with another task of its change lands at once through the land queue, graded by the finish gate, recorded `task_landed`; a failed one `task_land_failed`. Verify `coding-loop/FR-10175/S1`: `mix test test/lagrange/loop/task_land_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1078 -- never called land_task after a converged task
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_land_test.exs:34 -- no task_landed event for 1.1
- [x] 1.5 The land queue's findings are a step's verdict lines, never progress lines; the lander formats and commits before the gate; an archived change's tasks.md conflict takes the base's side in both rebases; a missing host helper is an environment wait. Verify `coding-loop/FR-10240/S1`..`S4`: `mix test test/gatehouse/open_spec/land_finding_classes_test.exs` in packages/gatehouse_openspec green. {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex -- restored the old raw tail, plain rebase and no format step
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_finding_classes_test.exs -- all four scenarios failed (0/4), and pass after
- [x] 1.6 `mix lagrange.loop status` shows the 6 h converged-to-landed ratio and the watch keeps a `land_ratio` item while it is under 0.8. Verify `coding-loop/FR-10241/S1` and `S2`: `mix test test/lagrange/loop/land_ratio_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land_ratio.ex:27 -- counted `landed` events alone, leaving `task_landed` out
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_ratio_test.exs:29 -- the figures read 1 landed of 5, not 2
