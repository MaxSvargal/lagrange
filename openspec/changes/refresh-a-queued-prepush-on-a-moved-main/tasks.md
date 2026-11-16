## 1. Confirm the push path

- [x] 1.1 {no-behavior: a reading; its result edits design.md} On dev1, read the update hooks of the Lagrange and RESHER mirrors under `PREPUSH_MIRRORS` and the seat clones' `origin`. Record in design.md, D5, whether a fast-forward push from the loop account to a lane branch is accepted. Verify that D5 names the hook. If the push is refused, stop and say so in the hand-back, since `deployment/FR-417` then needs the land tool to read R from the verdict instead. {tokens: 8000}

## 2. The gate refresh (`testing/FR-1316`)

- [x] 2.1 Write `testing/FR-1316/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gates_base_refresh_test.exs`, with a fixture checkout, a fixture bare remote and stub refresh scripts. S1 is red on the base, where the gate refuses. Then make `Gatehouse.Base.mirror/1` return a behind result apart from a fetch failure, and add the refresh to `Gatehouse.Gates.run_gate(:prepush, ...)`: run the command, check the base again, and start the child gate with the parent's `GATEHOUSE_HEAVY_RUN` token, at most twice (design D1, D2, D6). Verify S1 to S4 and the `testing/FR-1234` tests. Oracle: a child started without the parent's token takes a second host seat, which S1's one-holder check catches. {tokens: 50000}
  Fault-injection: packages/gatehouse/lib/gatehouse/base_refresh.ex -- `env: [{@count_env, Integer.to_string(count)}]` -> `env: [{@count_env, Integer.to_string(count)}, {"GATEHOUSE_HEAVY_RUN", nil}]` in Gatehouse.BaseRefresh.child/3, line 75 (the child waits for the seat its parent holds)
  Caught-by: packages/gatehouse/test/gatehouse/gates_base_refresh_test.exs:150 -- "a base that moved during the wait is refreshed and proved by a child in the same seats"

## 3. The unit merge (`deployment/FR-416`)

- [x] 3.1 After 2.1, write `deployment/FR-416/S1` to `S4` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, with fixture mirrors. S1 and S2 are red on the base, where no merge is made. Then, in `roles/loop_host/files/lagrange-prepush`, move the derive phase into a function, add the merge at checkout for a branch other than `main`, add a `--refresh SHORTSHA` entry that runs the forced checkout, clean, merge, `mix deps.get` and derive, and set `GATEHOUSE_BASE_REFRESH` in the unit for those runs only (design D3, D4). Verify S1 to S4 and the file's supersede and cancel scenarios. Oracle: a merge without `git clean` first fails S1 when the earlier derive left a changed `rehearsal.txt`. {tokens: 55000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- line 146 `git clean -fdxq -e deps -e _build ${assets:+-e "$assets/node_modules"}` deleted from the --refresh entry (the gate's refresh merges C over the rehearsal.txt the first derive left, and ends `conflicts in the tree`)
  Caught-by: packages/lagrange_host/test/loop_host_prepush_test.exs:734 -- "S1 the train that waited behind two runs is merged with main at its start and again on its gate's refresh"

## 4. The verdict and the push (`deployment/FR-417`)

- [x] 4.1 After 1.1 and 3.1, write `deployment/FR-417/S1` to `S3` first in the same file. S1 is red on 3.1, where the verdict names S. Then write `refreshed_from` in the verdict row, the `refreshed` line for `--wait`, and the leased fast-forward push on green (design D5). Verify S1 to S3. Oracle: a push without the lease overwrites T in S2. {tokens: 35000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- line 390 `--force-with-lease="refs/heads/$branch:$sha"` -> `--force` in the unit's green push (the push overwrites T, the person's later commit on land/x)
  Caught-by: packages/lagrange_host/test/loop_host_prepush_test.exs:856 -- "S2 a branch a person moved while the run ran keeps that commit, and the merge is not published"

## 5. Measure

- [ ] 5.1 {no-behavior: measurement} After 4.1 reaches dev1, count over one week the prepush logs that end with the `testing/FR-1234` refusal while their base merges cleanly, and the refreshed runs and their waits. Oracle: 0 such refusals. Write the counts with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}

## 6. Gates

- [x] 6.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate refresh-a-queued-prepush-on-a-moved-main --strict`. Verify that each exits 0. {tokens: 15000}
