## Context

`mix gatehouse.run GATE` calls `Gatehouse.Gates.main/3`, which runs the
gate module's steps through `Gatehouse.Gates.run/2`. A step starts once the
steps in its `needs` and `after` have finished, and is `:blocked` only when
a step in its `needs` ended `:failed`, `:blocked` or `:environment`
(`settle/3`). `after:` orders starts and ignores outcomes. Steps ready
together run side by side, each in its own `Task`.

Lagrange's `precommit` list comes from `Ops.Gates.list/1` through
`fan_out/1`: `:alone` steps (`format`) wait for `compile`; `:reads` steps
need `compile` and wait for the `:alone` steps; `:writes` steps keep a
chain. Nothing needs `format`, so a format red blocks no step. RESHER's
loop gate (`ResherGates.LoopGates`) runs its `mix precommit` alias as one
step named `precommit` beside `readonly`, `test_integrity` and
`dead_paths`; the alias itself stops at its first failing task, as a Mix
alias does.

The loop's check after a coder turn is `Lagrange.Loop.Runner.checked/7`,
which calls `run_check/2` and `Lagrange.Loop.Gate.check/4`
(`mix gatehouse.run precommit --base BASE --json`, `GATEHOUSE_LOOP=1`).
Nothing formats the tree between the turn and the check.

`Gatehouse.SourceCache.memoized/1` keeps the files read and the paths
globbed once per memo, and a memo lives in the process dictionary of the
process that made it. Each step runs in its own `Task`, so each step makes
its own memo. `scan-the-repository-once-per-gate-run` (`testing/FR-1055`,
approved, not started) shares one listing and one diff per run.

## Measurements

MEASURED 2026-11-14 on the loop host `dev1@130.17.17.61` (16 cores, load
120 to 170 during the window, 123 at 16:28 UTC; CPU pressure `some avg10`
76%, memory and IO pressure under 1%; 51 BEAM VMs, 11 `mix gatehouse.run
precommit` and 7 `mix prepush` processes at 16:28 UTC). Store: `psql -h
/var/run/postgresql -d lagrange_loop_dev1`, table `events`, kind
`gate_run`. The first `gate_run` row is 2026-11-13 13:15:29 UTC, so "the
last 3 days" holds about 27 hours.

Runs and hours:

```sql
select case when (data->>'exit')='0' then 'passed' else 'failed' end as result,
       count(*) as runs,
       round((percentile_cont(0.5) within group (order by (data->>'duration_ms')::numeric)/1000)::numeric,0) as median_s,
       round((percentile_cont(0.9) within group (order by (data->>'duration_ms')::numeric)/1000)::numeric,0) as p90_s,
       round(sum((data->>'duration_ms')::numeric)/3600000,1) as total_h
from events
where kind='gate_run' and data->>'gate'='precommit'
  and inserted_at > (now() at time zone 'utc') - interval '3 days'
group by 1 order by 1;
```

| Result | Runs | Median | p90 | Hours |
| --- | --- | --- | --- | --- |
| failed | 175 | 2358 s | 5156 s | 124.4 |
| passed | 253 | 349 s | 901 s | 33.3 |

By repository (`repo_root like '%resher%'`): Lagrange 92 failed (median
2570 s), 252 passed (median 351 s); RESHER 83 failed (median 2290 s),
1 passed.

First failing step. Each row's `data->>'log'` names a log file; a
read-only scan over the logs (`grep -m1` of the first `^red: STEP` line,
else the first JSON result line with `"status":"failed"`, and the
summary table after `^precommit:$` for each step's seconds):

| First red (Lagrange) | Runs | Step's own seconds, mean | Run wall, mean | Wall, hours |
| --- | --- | --- | --- | --- |
| `tree_guards` | 28 | 1720 | 2831 | 22.0 |
| `format` | 27 | 5 (median 1.8, max 24.6) | 4730 | 35.5 |
| `boundary.packages` | 15 | 1344 | 3095 | 12.9 |
| `source_rules` | 8 | 1753 | 2868 | 6.4 |
| other or none | 14 | | | |

The 88 logs with no step-level red are RESHER's: its bridge runs the
alias as one step, so the JSON names `precommit` (80), `test_integrity`
(2) or nothing. Classified by the alias's own output (which task's
signature appears last: `Compilation failed`, `Unused dependencies`, `mix
format failed`, ExUnit's `Finished in`, Credo's `Checking N source
files`), the 83 failed RESHER runs ended in: tests 59 (42.0 h, mean
2560 s), a lint after Credo 19 (1.1 h, mean 202 s), format 3 (0.8 h),
compile 1, not started 1.

Step seconds on this host (summary rows of 338 Lagrange runs; min and p10
are the least loaded runs seen, not an idle host):

| Step | min | p10 | median |
| --- | --- | --- | --- |
| `format` | 0.0 | 0.1 | 0.4 |
| `compile` (warm) | 0.1 | 0.2 | 1.8 |
| `complexity` | 0.7 | 1.6 | 6.6 |
| `shebang_mode` | 2.0 | 2.7 | 24.5 |
| `doc_links` | 3.0 | 5.9 | 52.7 |
| `readonly` | 0.2 | 7.0 | 47.0 |
| `deps.unlock` | 3.8 | 9.8 | 51.0 |
| `boundary.packages` | 29.6 | 84.8 | 394.6 |
| `tree_guards` | 34.4 | 120.1 | 725.3 |
| `source_rules` | 35.7 | 108.8 | 671.2 |
| `prompt_names` | 8.6 | 72.7 | 310.4 |

Over passed runs, `compile` plus the longest of `format`, `deps.unlock`,
`readonly`, `shebang_mode`, `complexity` and `doc_links` is median
52.8 s, p90 120.1 s; the longest other step is median 228.8 s, p90
579.3 s. The seven steps every run starts (`prompt_names`, `text`,
`dead_paths`, `quarantine`, `task_ledger`, `readonly`, `deps.unlock`) sum
to a median 901.5 s of step time per passed run, against a median wall of
349 s.

Run 252 (2026-11-13, `key-the-account-rules-products-rely-on` 1.1, 5729 s):
`format` FAILED 0.8 s, then `prompt_names` 5068.6, `source_rules` 4345.1,
`registries` 4316.9, `boundary.packages` FAILED 3850.4, `tree_guards`
3650.2. Run 3876: eight steps only, 82 to 93 s each, wall 149 s. Run 3149:
the same eight, 1.1 to 8.6 s, wall 17 s.

Idle reference of D2 (task 1.1), MEASURED 2026-11-19 on a workstation
(the owner's Mac, 14 cores; the loop host stayed above its core count):
three runs of `mix gatehouse.run precommit --all --json` in a scratch
checkout of `land/1118e` at `84b099004`, started at 1-minute loads of
10.4, 12.3 and 9.1, read from the summary table. Run 1 was the first on
the checkout; runs 2 and 3 found its builds warm. Seconds per run and
the median:

| Step | Run 1 | Run 2 | Run 3 | Median | Cheap |
| --- | --- | --- | --- | --- | --- |
| `compile` | 3.2 | 0.0 | 0.0 | 0.0 | yes |
| `format` | 0.8 | 1.4 | 1.4 | 1.4 | yes |
| `deps.unlock` | 5.7 | 4.8 | 3.6 | 4.8 | yes |
| `readonly` | 7.5 | 7.3 | 6.3 | 7.3 | yes |
| `shebang_mode` | 5.3 | 4.1 | 2.8 | 4.1 | yes |
| `complexity` | 11.0 | 6.7 | 5.8 | 6.7 | yes |
| `doc_links` | 7.3 | 7.4 | 7.1 | 7.3 | yes |
| `text` | 50.0 | 47.0 | 47.0 | 47.0 | no |
| `tree_guards` | 15.0 | 14.1 | 14.7 | 14.7 | yes |
| `boundary.packages` | 439.8 | 127.8 | 150.9 | 150.9 | no |
| `source_rules` | 121.8 | 101.0 | 103.2 | 103.2 | no |
| `alias_check` | 0.0 | 0.0 | 0.0 | 0.0 | yes |
| `check_comments` | 1.4 | 0.9 | 0.8 | 0.9 | yes |
| `migrations.check` | 4.3 | 3.5 | 2.0 | 3.5 | yes |
| `signal_listeners` | 0.2 | 6.6 | 4.3 | 4.3 | yes |
| `replay_keys` | 8.2 | 7.9 | 7.9 | 7.9 | yes |
| `image_packages` | 8.1 | 8.1 | 8.4 | 8.1 | yes |
| `ash_codegen` | 11.5 | 6.7 | 19.8 | 11.5 | yes |
| `loop.rehearsal` | 15.6 | 14.5 | 15.0 | 15.0 | yes |
| `ceilings` | 17.8 | 16.2 | 16.6 | 16.6 | no |
| `prompt_names` | 18.4 | 20.3 | 21.1 | 20.3 | no |
| `dead_paths` | 1.6 | 22.3 | 23.0 | 22.3 | no |

Every other step's median was over 24 s. The steps at or under 15 s are
`compile`, `format`, `deps.unlock`, `readonly`, `shebang_mode`,
`complexity`, `doc_links`, `tree_guards`, `alias_check`, `check_comments`,
`migrations.check`, `signal_listeners`, `replay_keys`, `image_packages`,
`ash_codegen` and `loop.rehearsal`. Of D2's candidates only `text` (47.0
s) is out; of the three that join only if measured, `tree_guards` joins
and `boundary.packages` and `source_rules` do not. `registries` failed
run 1 on its memory hold, at 159 MB against a 22 MB baseline, and peaked
at 21 MB in runs 2 and 3 on the same tree.

## Decisions

### D1. Tiers are a `needs` edge, not a second scheduler

`Gatehouse.Step` gains `tier: :cheap | nil`. When the run builds its waits
(`waits/1`), every step without `tier: :cheap` gets every cheap step of
the run added to its `needs`. `settle/3` already ends a step `:blocked`,
naming its blockers, when a step it needs failed, and the summary already
reports a blocked step as skipped. A cheap step that ends `:unaffected`,
`:earlier` or `:ok` blocks nothing. A cheap step's own `needs` stay as
declared (`format` and `deps.unlock` need `compile`), so `compile` is
cheap when warm and is itself part of the tier.

Alternative rejected: a loop over tiers that calls `run/2` once per tier.
It would duplicate the summary, the `on_result` stream and the slot
accounting, and lose `after: []` steps that span tiers.

### D2. Membership is measured, and the bound is checked

A step is cheap when its median wall on an idle reference run is at most
15 s. The idle reference is `mix gatehouse.run precommit --all` on the
loop host's `lagrange-runs.slice` at a 1-minute load under 16, three runs.
Candidates from the table: `compile`, `format`, `deps.unlock`, `readonly`,
`shebang_mode`, `complexity`, `doc_links`, `text`. `tree_guards`,
`boundary.packages` and `source_rules` join only if their idle median is at
most 15 s after `testing/FR-1293`; their 51 first reds make the measurement
worth a task (task 1.1), not a guess. `mix gatehouse.table` prints each
cheap step's last ledger median, and a cheap step whose median over its
last 20 ledger rows exceeds 3 times the bound is named as a warning, so a
step that grew is moved, not tolerated.

### D3. The off switch is an environment variable, not a flag

`GATEHOUSE_TIERS=off` leaves `needs` as declared, for a person who wants
every finding of a long refactor in one run. The loop and the reference
host never set it. Keep-going (`gates/FR-019`) still holds inside a tier
and between steps whose prerequisites passed: a cheap red is a failed
prerequisite of every later step.

### D4. One memo per gate run, joined by each step's process

`Gatehouse.Gates.run/2` makes one `SourceCache` memo before the first step
and puts it in each step's `Task` (`SourceCache.memoized(memo, fun)`), so
`once({:read, path})` and the listing of `testing/FR-1055` are computed at
most once per run. The memo holds only the files a step asked for; bytes
are kept while the run lives and dropped with the memo. `memoized/1`
already requires that files do not change while it runs; no step of a
check gate rewrites a tracked source file (`format` runs with
`--check-formatted`; the `:writes` steps write builds), so one read per
run is the read every step would have made.

### D5. The loop formats only what the turn changed

In `checked/7`, before `run_check/2`, the runner lists the files the turn
changed (`git diff --name-only` against the task's start commit, plus
untracked files), keeps those matching the project's formatter `inputs`
(`.ex`, `.exs`, `.heex` by default), and runs `mix format FILE...` in the
worktree with the turn's env and a 120 s timeout. It records a
`preformat` event with the file count and the rewritten count. A non-zero
exit or a timeout records the event with the exit and goes on to the gate,
which reports the failure as today. The runner commits each task, so a
rewrite lands in the task's commit with the coder's change.

## Thresholds

| Metric | Baseline (MEASURED 2026-11-14) | Target |
| --- | --- | --- |
| Wall of a failed precommit whose first red is cheap | 4730 s mean, 27 runs, red after 1.8 s median | median at most the cheap tier's wall plus 10 s |
| Cheap tier wall on the loop host, passed runs | 52.8 s median, 120.1 s p90 (computed from step rows) | at most 60 s median at a comparable load (load recorded) |
| Idle reference: cheap tier wall | not measured | at most 30 s |
| Sum of the seven always-run steps' seconds, passed runs | 901.5 s median | at most 450 s at a comparable load |
| Format reds at the loop gate | 30 in 27 h (27 Lagrange, 3 RESHER) | 0 a week, except a file `mix format` cannot parse |
| Failed precommit hours a day on the loop host | 124.4 h in 27 h | measured again a week after landing; no target set until the tier lands |

## Prior art

- GitLab CI and most CI systems run stages: a failed job in one stage stops
  the later stages, and every job of the failed stage still reports.
- The `pre-commit` framework and `lint-staged` run formatters on the staged
  files before the commit; a formatter that rewrites a file never fails
  the later checks.
- Credo builds one `SourceFile` per file and runs every check on it;
  ESLint parses each file once for all rules. The shared memo is the same
  idea for the gate's steps.
- Google's presubmit tiers run fast checks before the test tiers on the
  same change.

## Reuse record (Principle XI)

| Candidate | Verdict |
| --- | --- |
| `Gatehouse.Gates.waits/1`, `settle/3` | Reused: the tier is extra `needs`; the blocked result and its summary are unchanged. |
| `Gatehouse.Step` | Extended with `tier`. |
| `Gatehouse.SourceCache.memoized/1`, `memoized/2`, `once/2` | Reused: the run makes the memo, each step joins it. |
| `testing/FR-1055` run listing | Extended to bytes and hashes; its scenarios stand. |
| `Gatehouse.Catches` step ledger | Reused for D2's median check. |
| `mix gatehouse.table` | Reused to print the tier. |
| `Ops.Gates.fan_out/1` and `@classes` | Kept; the class decides overlap, the tier decides the barrier. |
| `Lagrange.Loop.Runner.checked/7`, `Lagrange.Loop.Git` | Reused for the changed files and the pre-gate run. |
| `verification/FR-1161` format-on-edit hook | Not reused: it runs only in sessions with the plugin, and the loop's agent CLI does not load it. |
| `mix gatehouse.fix` | Not reused before the gate: it runs the whole `precommit` scoped by the diff, the cost this change removes. |

## Enforcement

- `testing/FR-1292` scenarios in `packages/gatehouse/test/gatehouse/gates_tier_test.exs`.
- `testing/FR-1293` in `packages/gatehouse/test/gatehouse/run_memo_test.exs`, with a counting file reader.
- `coding-loop/FR-452` in `packages/lagrange_loop/test/lagrange/loop/preformat_test.exs`.
- D2's bound: a warning row of `mix gatehouse.table`, read by the weekly report.

## Risks / Trade-offs

- [A slow finding waits one more run] A person with a cheap red and a slow
  red sees the slow one only after fixing the cheap one. The cheap fix is
  seconds; `GATEHOUSE_TIERS=off` runs everything.
- [Memo memory] Bytes of every file read stay for the run. Lagrange's
  tracked text is tens of MB; the memo drops with the run. Task 2.2
  records the VM's peak memory before and after.
- [A pre-format hides a coder's habit] The loop's `preformat` event counts
  rewrites, so a model that never formats shows in the report.

## Migration Plan

Gatehouse first; Lagrange marks its cheap steps in `Ops.Gates`; products
get the preset's marks at their pin bump. The loop change lands with the
next loop restart. Rollback is a revert; `GATEHOUSE_TIERS=off` turns the
barrier off without one.

## Open Questions

- RESHER's precommit tests: 59 failed runs reached `test --stale` and ran
  about 4000 tests each in a fresh loop worktree. Options: (a) RESHER's
  bridge splits its alias into gate steps so the tier and `affected`
  selection reach it; (b) the loop carries a warm stale manifest into each
  worktree; (c) leave it. Recommendation: (a), as a RESHER change.
  Decision (orchestrator for the owner, standing permission 13,
  2026-11-14): (a), as a RESHER change. Also note that
  `start-loop-worktrees-from-a-warm-build` seeds each loop worktree's
  `_build` from a warm build, which carries the stale manifest of (b);
  measure RESHER's `test --stale` count again after it lands before
  sizing the RESHER change.
