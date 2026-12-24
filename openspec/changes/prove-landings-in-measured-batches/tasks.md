## 1. Measure and size

- [ ] 1.1 Classify the 40 runs of the MEASURED 2026-11-15 sample by failing step and duration, and write the result with the sample to `docs/agents/measurements.md` as `MEASURED <date>`: the 12 short reds, the 9 long reds with their failing step, and which steps run under 60 s. Any step that failed in two or more long reds and runs under 60 s goes into the default `cheap:` list. Verify `mix gatehouse.openspec.check` passes with the record. {tier: standard}
  {no-behavior: measurement record; no logic}
- [ ] 1.2 Write `coding-loop/FR-457/S1`, `S2` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_batch_size_test.exs` as a pure-function test over `Gatehouse.OpenSpec.Land.BatchSize`; red on `main`. Then add the function with the formula of design D4. Verify S1 to S3. Oracle: p = 0.3 gives K = 1 and p = 0.2 gives K = 2 by hand-computed costs, and a window of 9 gives 1; a formula that ignores the 2K - 1 cap gives K = 8 at p = 0.3 and fails S1. {tier: standard}
  Fault-injection: drop the `2K - 1` cap, and then the cold-window rule.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_batch_size_test.exs`.
- [ ] 1.3 Write `coding-loop/FR-457/S4` first in the same file over a fixture land log; red until `mix gatehouse.land stats` exists. Then add `stats` with p, window, K, seat-minutes per landed entry, heavy runs per landed entry and the late-red share. Verify S4. Oracle: the printed numbers equal values computed in the test from the log. {tier: standard}
  Fault-injection: count cheap-tier returns in p.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_batch_size_test.exs`.

## 2. Test what lands

- [ ] 2.1 Write `coding-loop/FR-454/S1` and `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_proof_test.exs` over the fixture repository of `land-every-lane-through-one-queue` with a counting step runner; red on `main`. Then run the heavy tier on the throwaway merge tree and record the tree verdict. Verify S1 and S4. Oracle: the runner's tree id equals the merge's tree and the base's tree after landing; heavy runs counted equal landed lanes. {tier: standard}
  Fault-injection: run the heavy tier on the lane's own head.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_proof_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-454/S2` and `S3` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`; red on `main`. Then make `lagrange-prepush` print the queue notice and exit 0 for a queued branch unless `--solo`, and add `enqueue --solo`. Verify S2 and S3. Oracle: no unit starts for a queued branch and one starts for a solo one. {tier: standard}
  Fault-injection: ignore `--solo`.
  Caught-by: `packages/lagrange_host/test/loop_host_prepush_test.exs`.

## 3. The cheap tier

- [ ] 3.1 Write `coding-loop/FR-455/S1`, `S2` and `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_cheap_tier_test.exs`; red on `main`. Then add `cheap:` to `.gatehouse.exs` reading, the default list and the parallel run on the light slots with caps. Verify S1, S2 and S4. Oracle: the returned entry's report names the check, no heavy seat was requested for it, and the overlap shows in the runner's log. {tier: standard}
  Fault-injection: run the cheap checks after the heavy seat is taken, and then treat an over-cap check as red.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_cheap_tier_test.exs`.
- [ ] 3.2 Write `coding-loop/FR-455/S3` first in the same file; red until a pass is keyed by merge tree and dropped when the base moves in a touched file. Then add the keying. Verify S3. {tier: standard}
  Fault-injection: keep the pass after the base moved.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_cheap_tier_test.exs`.

## 4. Batch and bisect

- [ ] 4.1 Write `coding-loop/FR-456/S1`, `S2` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_batch_test.exs` with a scripted heavy step per entry; red on `main`. Then add the K-entry merge, the conflict exit via the forecast of `coding-loop/FR-357`, bisection and the culprit return. Verify S1 to S3. Oracle: heavy run counts of 1 and at most 5, and the base moves once on green. {tier: standard}
  Fault-injection: bisect from the last entry only, and then land the batch when any half is green.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_batch_test.exs`.
- [ ] 4.2 Wire K from `coding-loop/FR-457` into the picker and verify one end-to-end scenario with p = 0.4 (K = 1) and p = 0.05 in the same file.
  Fault-injection: a fixed K of 4.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_batch_test.exs`.

## 5. Supersede and order

- [ ] 5.1 Write `coding-loop/FR-458/S1`, `S2` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_supersede_test.exs`; red on `main`. Then add the in-place replace, the batch rebuild, the discard and the single-entry cancel. Verify S1 to S3. Oracle: the old sha never appears in a runner log in S1; the new sha has the old sequence number in all three. {tier: standard}
  Fault-injection: give the new sha a new sequence number, and then cancel a running batch of two.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_supersede_test.exs`.
- [ ] 5.2 Write `coding-loop/FR-459/S1`, `S2` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_priority_test.exs`; red on `main`. Then add ranks, the dependency read from `.openspec.yaml` and aging. Verify S1 to S3. {tier: standard}
  Fault-injection: order by sequence only, and then drop aging.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_priority_test.exs`.

## 6. Skills and re-measure

- [ ] 6.1 Write the skill test first: `lagrange-orchestrator/references/lanes.md` names `mix gatehouse.land enqueue` and states that a queued lane runs no solo prepush, with `--solo` the exception. Then rewrite the file. Verify the test and the `prompt_names` step of `mix precommit`. {tier: standard}
  {no-behavior: skill text; the plugin test guards it}
- [ ] 6.2 After 20 lanes have landed through the new path, run `mix gatehouse.land stats` and the dev1 sample query, and record seat-minutes per landed lane, full runs per landed lane and the late-red share against the targets as `MEASURED <date>` in `docs/agents/measurements.md`. If a target is missed, write the next change from the numbers. {tier: standard}
  {no-behavior: measurement record; no logic}

## 7. Gates

- [ ] 7.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm this change's ids are still its own, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate prove-landings-in-measured-batches --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
