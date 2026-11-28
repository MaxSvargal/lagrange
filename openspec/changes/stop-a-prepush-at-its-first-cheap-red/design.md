## Context

See proposal.md, Why. `Gatehouse.Gates.run/2` schedules steps by `needs`
and `after` and runs ready steps side by side; a failed step only skips
the steps that `need` it. `GATEHOUSE_KEEP_GOING` is read in
`Gatehouse.Tests.Lanes` and stops lanes inside `affected` only
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:498`, `packages/gatehouse/lib/gatehouse/tests/lanes.ex:703`). `Gatehouse.Catches` appends a
`gate_step` event with status, seconds and tree for each step that ran
(`catches.ex:121`).

## Evidence

MEASURED 2026-11-16 on dev1, prepush b0216ad8: `loop.rehearsal` failed
after 12 s; the run took 111 minutes, `affected` 5,237 s of it.

MEASURED 2026-11-16 over the 255 prepush logs in the dev1 prepush log
directory: about 22 runs failed a step whose time in that run was under
60 s and still ran `affected`. The step was `loop.rehearsal` in 17 runs;
`text`, `image_packages`, `tree_guards` and `openspec.check` (57 s) in the
rest. The `affected` time of those runs sums to about 38,000 s, near
29 minutes a run. In the same logs the static steps of a green run end
before `affected` starts, since `affected` needs `compile` and the build
writers, so the stop costs a green run nothing.

## Goals / Non-Goals

**Goals:** no seat time after a cheap red; no wait added to a green run;
findings of every cheap step still printed.

**Non-Goals:** a stage for `mix precommit`; a new history file; ordering
steps (`testing/FR-1219`).

## Decisions

- **D1. The stage is measured, not declared.** A step is cheap when its
  median passing time over the last 50 `prepush` `gate_step` events is
  under the threshold, with at least 5 passes. *Alternative:* a
  `stage: :cheap` key on each step in the gate list. Rejected: it goes
  stale as steps grow (`openspec.check` is at 57 s and climbing) and each
  product would have to tag its own list.
- **D2. Nothing waits for the stage.** Expensive steps start when ready,
  as today; a cheap red stops them. *Alternative:* hold every expensive
  step until the cheap stage ends. Rejected: it adds up to 60 s to every
  green run, and the log shows a green run gains nothing from it.
- **D3. Cheap steps finish.** After a cheap red the other cheap steps run
  to their end, so a run still reports every cheap failure, at most 60 s
  more. Expensive steps are stopped the way `Gatehouse.Capped` ends a
  step over its heap cap, and record no pass, so the next run reruns them.
- **D4. The rule is on by default for the gate named `prepush`.** The
  setting is read in `Gatehouse.Gates.main/3`, so each product's prepush
  gets it with no edit. `--all` and `GATEHOUSE_CHEAP_STOP=0` turn it off
  for a run that must report everything.
- **D5. Enforcement.** `testing/FR-1308/S1` and `S2` run a fixture gate
  with stub steps and assert on the summary and on the start events of
  the stopped steps; S5 compares step start times with the rule on and
  off.

## Reuse record

- `Gatehouse.Catches` `gate_step` events: adopted as the duration source;
  `schedule-gate-work-by-measured-cost` D4 reads the same medians, and
  whichever lands second reuses the other's reader.
- `Gatehouse.Capped`, which kills a step over its heap cap: adopted for
  the stop.
- The run-wide failed flag of `testing/FR-1123` (`slim-the-docker-tier`
  Decision 11, task 10.1): adopted; this change reads the same flag and
  adds what it leaves out, the unit lanes and running steps outside the
  cheap stage. FR-1123's sentence that `GATEHOUSE_KEEP_GOING=1` keeps
  every lane would contradict `testing/FR-1308/S3`, so
  `slim-the-docker-tier/scr/003-a-cheap-red-still-runs-the-unit-lanes.md`
  asks for an exception there.
- `GATEHOUSE_KEEP_GOING` in `Gatehouse.Tests.Lanes`: not adopted; it is a
  lane-level stop inside one step and stays as it is.
- `testing/FR-1236` preflight of `fail-a-gate-in-seconds-on-a-missing-input`:
  not adopted; it checks inputs before any step and has no step results
  to stop on.
- `testing/FR-1219` ordering: complementary; it makes the likelier red
  start first, this rule makes that red end the run.

## Risks / Trade-offs

- [A cheap step that fails for a reason a later step would explain]
  The findings of the cheap stage still print; `--all` runs everything.
- [A flaky cheap step ends runs] It already turns the run red; the stop
  only ends it sooner. `step_flake` events name it.
- [A step drifts across the threshold] The stage line at the start of the
  run names the stage, so a reader sees which steps can stop it.

## Migration Plan

None: the rule reads existing events. Roll back with
`GATEHOUSE_CHEAP_STOP=0` in the host's prepush environment.
