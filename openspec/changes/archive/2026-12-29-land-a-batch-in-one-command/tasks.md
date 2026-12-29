## 1. Import by tree

- [x] 1.1 Write `testing/FR-1233/S1` and `S2` first in `packages/gatehouse/test/gatehouse/pass_import_tree_test.exs` with a fake remote row; S1 is red on the base, where `check_clean/3` refuses a dirty checkout. Then compare the remote tree with `COMMIT^{tree}` (design D5). Verify S1, S2 and `pass_import_test.exs`. Oracle: comparing with the working tree's hash passes S1 only when the checkout is clean; dropping the tree check passes S2.
  Fault-injection: packages/gatehouse/lib/gatehouse/pass_import.ex -- `check_clean/3` run for every checkout (the base), and `tree in rows` replaced by `rows != []`
  Caught-by: packages/gatehouse/test/gatehouse/pass_import_tree_test.exs:35 -- "a dirty checkout on another branch takes the pass of the commit's tree"; :55 -- "a remote tree that differs is refused naming both trees"
  Note: `check_clean/3` still runs for a checkout at COMMIT, so `testing/FR-1111/S3` holds; scr/001 asks to retire it.

## 2. Forecast and drivers

- [x] 2.1 Write `coding-loop/FR-357/S1` to `S3` first in `ops/test/land_plan_test.exs` with fixture repositories; S1 is red on the base, where `mix lagrange.land` has no `--plan`. Then add the forecast and packing of design D1 and D2. Verify S1 to S3. Oracle: packing by conflict alone puts A and B together in S1; ignoring `.gitattributes` splits S2.
  Fault-injection: ops/lib/land_plan.ex -- `apart?/4` reduced to the conflict test alone; `drivers` set to an empty set (merge attributes ignored)
  Caught-by: ops/test/land_plan_test.exs:43 -- "two lanes on one prose file go to different batches and the plan moves no ref"; :57 -- "lanes that share only a path with a merge driver share a batch"
- [x] 2.2 Write `coding-loop/FR-358/S1` to `S3` first in `packages/gatehouse/test/gatehouse/merge_drivers_test.exs` with real `git merge` runs in temp repositories; S1 is red on the base. Then add the `tasks` and `regenerate` drivers, the `.gitattributes` lines of design D3 and their `mix setup` registration. Verify S1 to S3. Oracle: a `tasks` driver that keeps either side on any conflict passes S1 and fails S2.
  Fault-injection: packages/gatehouse/lib/gatehouse/merge_drivers.ex -- `pick/1` keeps the ours side of any task block (key check and `block/3` fallback removed); `write_all/2` skips the writer
  Caught-by: packages/gatehouse/test/gatehouse/merge_drivers_test.exs:72 -- "a task reworded on both sides stays in conflict"; :110 -- "a task ticked on both sides with different notes stays in conflict"; :130 -- "a snapshot both sides changed is its writer's output on the merged tree"
  Note: a tick resolves per task block (the task line and the indented lines under it), so a tick that adds its `Fault-injection:` and `Caught-by:` lines still merges (:98).

## 3. The command

- [x] 3.1 After 1.1, 2.1 and 2.2, write `coding-loop/FR-359/S1` to `S4` first in `ops/test/land_batch_test.exs` with a local bare remote, a stubbed queue and stubbed prepush verdicts; S1 is red on the base, where the command stops at the push string. Then add the queued prepush, the import, `--push` with the lease of design D6 and the bisection call. Verify S1 to S4 and the existing `Ops.Land` tests. Oracle: a push without leases overwrites the moved main in S2; a step run in the caller's checkout changes its status in S1.
  Fault-injection: ops/lib/land_batch.ex -- `push_args/3` with `--force` and no leases; `merge/2` run in the caller's checkout; `prepush/2` green on any waited status
  Caught-by: ops/test/land_batch_test.exs:141 -- "main moved during the prepush is merged and proved once more before the push"; :154 -- "a second move stops the landing naming both heads and pushes nothing"; :108 -- "a green batch rehearses in one turn, imports its pass and lands"; :191 -- "the verdict is the waited run's status, not the queueing step's"
  Note: the bisection lives in `Ops.Land.Batch` (FR-1221 has no implementation on the base); the queue adapter calls `mix gatehouse.heavy enqueue`/`wait` of the draft heavy-queue change, which the base lacks.
- [x] 3.2 After 3.1, replace the landing paragraph of the `lagrange-lane-protocol` skill and `docs/agents/gates.md` with one line naming `mix lagrange.land`. Verify `mix openspec.check` passes its prompt-names check. {no-behavior: text only}

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate land-a-batch-in-one-command --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}

## 5. Amendment 2026-11-14: derived checks before the seat

- [x] 5.1 After 3.1, write `coding-loop/FR-440/S1` to `S4` first in `ops/test/land_derived_test.exs` with a fixture product, fake check and fix scripts and a stubbed queue; S1 is red on the base, where the landing enqueues at once. Then add the `derived:` setting and the step of design D8 to `Ops.Land.Batch`. Verify S1 to S4 and `ops/test/land_batch_test.exs`. Oracle: running the fix for a `:reviewed` check commits a file in S2; counting a timed-out check as red blocks S3.
  Fault-injection: ops/lib/land_batch.ex:231 -- derive/2 runs the fix of a `:reviewed` check too
  Caught-by: ops/test/land_derived_test.exs:110 -- "a red reviewed check stops the landing with its fix and lane, fixing nothing"
  Fault-injection: ops/lib/land_batch.ex:243 -- a check past its cap counts as red
  Caught-by: ops/test/land_derived_test.exs:124 -- "a check past its cap is reported unchecked and the prepush is enqueued"
- [x] 5.2 {no-behavior: measurement} After 5.1, run the two RESHER checks cold and warm in a merged tree and record their seconds as `MEASURED <date>` in `docs/agents/measurements.md`; set the `cap_seconds` of RESHER's declaration from them. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
