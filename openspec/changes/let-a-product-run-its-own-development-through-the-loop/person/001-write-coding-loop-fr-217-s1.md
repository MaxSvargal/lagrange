Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Write `coding-loop/FR-217/S1` to `S4` first (S1 is the default that now skips `person`; S2 is the old picker) in `packages/lagrange_loop/test/lagrange/loop/task_picker_test.exs` beside the existing picker tests, writing the non-ASCII prefix as Unicode escapes; red on the branch point for S1 and S3, since the default does not yet skip `person`, and green for S2 because it is the old behaviour. Then change `Tasks.runnable?/1` to `runnable?/2` taking `wait_on`, give `Tasks.open/3` the setting with the default list `["operator", "person"]` (the one default change of this draft), and pass `config[:wait_on]` from the runner and the watch's row reader (design D6). Verify S1 to S4; the existing picker scenario of `coding-loop/FR-002` has no person-marked task, so it stays unedited and green, and a grep of the existing picker tests for `person` confirms it. Oracle: the lists of runnable ids equal the scenarios' expected ids, and under the defaults a task carrying `` is not listed; a prefix matched with `String.contains?/2` instead of `starts_with?/2` skips task 1.3 and fails S3.

Task 7.1 of tasks.md.
