## 1. The count

- [ ] 1.1 Write `coding-loop/FR-554/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/attended_only_test.exs`, ticking the watch on a fixture repository with a scripted coder as `watch_finished_test.exs` does; red on `main`, where S1 starts a loop of 91 because `tasks` counts 2. Then add `Tasks.skips/2` by design D1 with a reason kind per skipped task, rebuild `pick/2` on it, set the row's `tasks` and `skipped` from it, and add the start-pass branch and the `every open task is skipped:` line. Verify the four scenarios and the existing `watch_*_test.exs` pass. Fault-injection plan: count `runnable?/1` again; S1 starts a loop. Second: leave `line_tasks` packing on the old count; S4 starts two lines. Third: drop the `unready` kind; S3's line lacks `1 unready`. Oracle: in S1 the scripted coder records no call across three ticks and `status` prints the exact line. {after: none} {tokens: 50000} {tier: standard}

## 2. The person item

- [ ] 2.1 Write `coding-loop/FR-555/S1` to `S5` first in the same file; red on `main`, where no item names 91. Then add the `attended_only/2` pass of design D2 beside `critical/2`, with `key: "attended-only:<change>"`, `Inbox.revise/3` on a changed list and `Inbox.close/3` on the prefix, and append the item to the D1 waiting line. Verify the five scenarios and `watch_finished_test.exs` pass. Fault-injection plan: open the item without a key; S1 lists three items after three ticks. Second: skip `Inbox.revise/3`; S2's reason lacks 3.3. Third: skip the prefix close; S3 keeps the item open. Fourth: open the item for every row with `tasks == 0`; S5 finds an item naming 93. Oracle: `Inbox.items/1` holds exactly one open row with key `attended-only:91` after S1's three ticks. {after: 1.1} {tokens: 40000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate never-start-a-change-with-only-attended-tasks --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 2.1} {tokens: 10000} {tier: standard}
