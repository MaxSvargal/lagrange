## 1. The range check

- [x] 1.1 Write `verification/FR-1424/S1` to `S5` first in `packages/gatehouse/test/gatehouse/message_check_test.exs`, over a scratch repository whose base commit holds Cyrillic, built from code points so the file holds none; red while `Gatehouse.MessageCheck` does not exist. Then add `Gatehouse.MessageCheck` (`range/2`, `text/1`, `format/1`) by design D3. Verify S1 to S5. Fault-injection plan: judge the whole history instead of the range; S1 fails. Second: skip a commit whose subject starts `fixup!` or `Merge`, as the commit-msg hook does; S3 fails. Third: a Russian quote in a person trailer on line 4 is reported as line 1; S2 fails. Oracle: a check that refuses every message passes S2 and S3 and fails S1. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/message_check.ex -- the whole history of HEAD is judged instead of the range
  Caught-by: packages/gatehouse/test/gatehouse/message_check_test.exs -- "English messages in the range pass and old history is not judged"

## 2. The message-only hooks directory

- [x] 2.1 Write `verification/FR-1425/S1` to `S4` first in `packages/gatehouse/test/mix/tasks/gatehouse_githooks_only_test.exs`; red while `--only` is an unknown option. Then add `priv/githooks/commit-msg-only/commit-msg`, `Gatehouse.Githooks.commit_msg_dir/0`, the `--only commit-msg` option of `mix gatehouse.githooks` and the directory's recognition as gatehouse's. Verify S1 to S4. Fault-injection plan: link `pre-push` into the message-only directory; S1 fails. Second: accept any `--only` value as commit-msg; S3 fails. Third: a Russian quote in a person trailer committed in the clone; S2 fails if the wrapper does not run the check. Oracle: an install that sets the full hooks path passes S2 and fails S1. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.githooks.ex -- any `--only` value is taken as `commit-msg`
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_githooks_only_test.exs -- "an unknown --only value is refused and installs nothing"

## 3. The landing paths

- [x] 3.1 Write `verification/FR-1426/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/land_messages_test.exs`; red while `Land.land/5` judges no message. Then add the merge message check and the `old..HEAD` check of design D3 to `Lagrange.Loop.Land`, reported as gate findings. Verify S1 to S4. Fault-injection plan: judge `HEAD~1..HEAD` only; S3 fails. Second: judge before the rebase against a stale base; S2 judges extra commits. Third: a merge commit inside the branch is skipped; S3 fails. Oracle: a check that refuses every branch fails S1. {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex -- only `HEAD~1..HEAD` is judged instead of every commit after the base
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_messages_test.exs -- "a fixup commit and a merge commit inside the branch are judged"
- [x] 3.2 Write `verification/FR-1426/S5` and `S6` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_messages_test.exs`, and `S7` and `S8` in `approve_message_test.exs`; red while the queue and `approve` judge no message. Then add `Steps.messages/2` between the rebase and the gate of the queue's landing, and `commit_text` in `Approve.approve/3`. Verify S5 to S8. Fault-injection plan: run the messages step after the finish gate; S5 sees gate steps run and fails. Second: judge the person only, not the extra trailers; S8 fails. Third: check after the files are written; S7 sees a changed status and fails. Oracle: a step that always passes fails S5. {tokens: 25000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex -- the queue's `messages` step always passes
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_messages_test.exs -- "a lane with a fixup holding Cyrillic fails at messages with the sha, the gate never runs"

## 4. The mirror hook

- [x] 4.1 Write `deployment/FR-604/S1` to `S6` first in `packages/lagrange_host/test/loop_host_msgcheck_hook_test.exs`, over a real bare repository and real pushes; red while the hook file does not exist. Then add `files/lagrange-msgcheck-pre-receive` and the `mirrors.yml` task for every repository row. Verify S1 to S6. Fault-injection plan: judge `rev-list NEW` without `--not --all`; S1 fails on old history. Second: exit 0 when `rev-list` fails; fail-closed is lost, caught by a push of a non-listable ref in review. Third: install the hook only on rows with a forward; S5 fails. Fourth: judge the pushed tip only; S3 misses the merge and fails. Oracle: a hook that refuses every push fails S1 and S4. {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive -- the new commits are listed with `rev-list NEW`, without `--not --all`
  Caught-by: packages/lagrange_host/test/loop_host_msgcheck_hook_test.exs -- "an English push on top of Cyrillic history passes"
