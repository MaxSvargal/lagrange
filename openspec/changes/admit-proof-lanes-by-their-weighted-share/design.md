## Context

See proposal.md, Why. `Gatehouse.Budget.idle_reader/1` samples the host's
idle share from `/proc/stat` every second (`packages/gatehouse/lib/gatehouse/budget.ex:325`), and
`Gatehouse.Tests.Lanes` admits a lane while those idle cores, less lanes
in the settle window, stay above the headroom (`testing/FR-1242`). The
memory side already reads the run's own control group and its ancestors
(`memory.high`, `memory.max`). The `loop_host` role sets `CPUWeight=1000`
on `prepush.slice` and `heavy.slice` and `CPUWeight=100` on `app.slice`
(`roles/loop_host/templates/*.slice*.j2`).

## Evidence

MEASURED 2026-11-16 on dev1, prepush b0216ad8: 111 minutes wall at about
2.2 cores on average; `affected` 5,237 s over 1,643 of 1,658 items; the
step reported "most items at once 3, held there by idle cores", and its
progress lines show 1 running lane beside about 3 idle cores for most of
the step. The host load average was about 50 on 16 cores, from loop turns
in `app.slice`. The static steps (`boundary.packages` 1,274 s, `sobelow`
1,101 s, `ansible_lint` 153 s, `gettext` 127 s) had all ended before
`affected` began (the last `boundary.packages` log line is 1,269,
`affected`'s first 1,270), so in that run no static step competed with
the lanes; the lanes were held by the host-wide idle count alone.

## Goals / Non-Goals

**Goals:** a weighted run uses the CPU its weight entitles it to; static
steps that will overlap the lanes under `testing/FR-1124` do not take the
lanes' cores.

**Non-Goals:** changing weights; a hard CPU quota (`cpu.max`) on steps;
any change on a host without weights.

## Decisions

- **D1. Share from weights and live use.** For each level from the run's
  group up to the root's child, read `cpu.weight` of the group and of its
  siblings, and the siblings' `cpu.stat` `usage_usec` over the reading
  window. Down each level from the root's child, the cores the parent is
  owed are split by weight among the group and its siblings that used
  CPU, and a sibling whose use is below its part keeps only its use, the
  rest split again among the others, since the kernel gives an unused
  share away (scr/001). *Alternative:* read `cpu.pressure`.
  Rejected: pressure says the run waits, not how many more lanes it may
  start.
- **D2. Larger of the two.** Idle cores are still free whatever the
  weights, so the count is the larger of host idle and owed-less-used; a
  quiet host behaves as today.
- **D3. Niceness, not a quota, for other steps.** While the suites step
  runs and the lane pool holds or queues a lane, `Gatehouse.Gates.Yield`
  renices to 10, once a second, each OS process a port of another step
  opened and its descendants; a step's ports are found by the group
  leader `Gatehouse.Gates` gives the step. Children forked after a sweep
  inherit 10. Within one group the scheduler then gives lanes the cores
  first, and the step still uses whatever the lanes leave. A `nice -n 10`
  prefix is not used: a step is a function in the gate's VM that spawns
  its own commands, so `Gatehouse.Gates` has no command line to prefix.
  *Alternative:* `cpu.max` on a sub-group per step. Rejected: the run's
  unit may not create sub-groups on every host, and a quota idles cores
  the lanes do not want. *Alternative:* a `nice` prefix in every step's
  own runner. Rejected: it touches each step, and a step that forgets it
  takes the lanes' cores unseen.
- **D4. Same sampler.** The share is read in the sampler process of
  `idle_reader/1` on the same cadence, so no reader call waits.
- **D5. Enforcement.** `testing/FR-1312/S1` to `S3` run the reader over a
  fixture control group tree in a temporary directory (weights and
  `cpu.stat` files written twice); S4 sits beside the lane runner tests of
  `testing/FR-1242/S1` and `S2` in `live_admission_test.exs`. `testing/FR-1313` reads the niceness of a stub
  step's process with `ps -o ni=`.

## Reuse record

- `Gatehouse.Budget.idle_reader/1` and the cgroup memory readers of
  `testing/FR-1242`: adopted; the share reader joins them.
- `admit-loop-turns-by-measured-load` (`coding-loop/FR-413`): not
  adopted; it admits loop turns by host load, the other side of the same
  host, and does not size suite lanes.
- `give-the-main-proof-priority` (`testing/FR-294`): complementary; it
  orders runs, this rule lets the admitted run use its weight.
- `systemd-run --nice`: not adopted; a step's commands are children of
  the gate's VM, and `renice` on their pids needs no unit.

## Risks / Trade-offs

- [The share is not free the instant lanes start] The kernel takes CPU
  from lower-weight groups within a scheduling period, so the lag is
  milliseconds; the settle window of `testing/FR-1242` already spaces
  starts.
- [Loop turns in `app.slice` slow down while a prepush runs] That is the
  weight the role chose; a turn's own admission (`coding-loop/FR-413`)
  sees the load.
- [A static step on the critical path runs slower beside lanes] In a run
  where it ends after the suites it does; the summary's step times show
  it, and `testing/FR-1313` only applies while lanes run or wait.
- [A step's new command runs at the gate's niceness until the next
  sweep] Up to one second per command; a long scan is caught on the next
  sweep, and the descendants it forks after that inherit 10.

## Migration Plan

None: hosts without weights read as today. Roll back by reverting the
reader; the slices keep their weights.
