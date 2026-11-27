## Context

The lane gate (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`) runs a bundle in a free
seat of REPO. A seat is a clone with its own `deps` and builds, held by a lock directory
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:289`) that a run takes in `take_seat`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:807`). Its run log is kept as
`lane-gate-REPO-N.last.log` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:715`), one
per seat, overwritten by the next run. The clean before and after a run keeps `deps` and every `_build`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:725` and `:1061`). No file records which
seat gave which verdict on which tree, so a seat that is red on its own looks like a red base.

## Goals / Non-Goals

Goals: see a seat that disagrees with the others on the same tree, take it out of service, heal it, and still give the
lane a verdict from a healthy seat, all in the run that found it. Non-Goals: see proposal.md.

## Decisions

### D1. The seat log

At the entry's end, under the claim lock, one tab-separated row is appended to `$LANE_GATE_LOGS/lane-gate-REPO-seats.log`:
UTC time, seat, gate, tree, exit, the failed steps (from the gate's `precommit: N failed, M skipped: STEPS` line, else
empty), and a last field `healed` on a heal row. Rows older than 30 days are dropped when the file is rewritten. A joined
run (deployment/FR-447) writes no row of its own.

Rejected: reading the `.last.log` files. Each holds one run only.

### D2. Suspect

A red run's seat is suspect when either holds:
1. a step it names failed, and the seat log holds a row of the same tree on another seat where that step is not failed
   and the gate ran it (exit 0, or the step absent from a red row of the same gate); or
2. its run log matches the dependency error pattern, `LANE_GATE_SUSPECT_RE` in `lane-gate-REPO.env`, by default
   `required :[a-z_]+ option not found`, the message of Spark's option validation, which a dependency raises at compile
   time when its own build is wrong.

Trigger 2 is needed because a seat that is red on every tree it takes never meets a green row of the same tree when
lanes do not repeat it. Rejected: comparing the md5 of dependency beams across seats. The beams embed paths and differ
on healthy seats too (evidence 1).

### D3. Quarantine, heal and the one rerun

On a suspect seat the entry keeps that seat's lock, writes `quarantined` in it with the reason, and:
- starts the heal under that lock: `rm -rf` of `CLONE/_build/test` and of each `CLONE/packages/*/_build/test`, nothing
  else; the lock goes when the heal ends, so the seat is out of service until then;
- claims another free seat for the same bundle and gate (the normal claim, which skips a lock that is held), runs it
  once and exits with its status. When no other seat is free within the run's wall, it exits with the suspect run's
  status and says so;
- prints and logs `lane-gate: seat N of REPO diverged on STEP; healed; rerun on seat M` (or `quarantined; no seat for a
  rerun`). The verdict that reaches the client is the rerun's, and it names both seats.

A rerun that is red too is the run's verdict and is never rerun again. The healed seat's row is written all the same, so
the log shows the event.

Rejected: removing the whole seat clone. `deps` and the root `_build/dev` cost a fetch and a cold compile of every
dependency and are not the suspect. Rejected: healing without a lock. A claim could take the seat mid-removal.

### D4. The report

`lagrange-lane-gate REPO seat-health` reads the seat log and prints one line per seat: divergence events in the last 7
days and, per event, minutes from its first suspect row to the heal row. It runs no gate and takes no seat.

## Evidence

1. Lane gettextfix-1126 (report `~/lanes/gettextfix-1126.md`, outside the repository), probes with
   `lagrange-lane-gate lagrange precommit-step:gettext` on 2026-11-26:

   | run | seat | tree | result |
   |---|---|---|---|
   | probe 1 | 4 | 024da7e7 | green, 4 catalogues fresh |
   | probe 2 | 2 | 2cd69b4c | red, required :repo option not found |
   | probe 3 | 2 | a34c1f1f | red |
   | probe 4 | 1 | f1e8bc2b | green |
   | probe 6 | 2 | 17935b49 | red |
   | probe 7a | 1 | 8969e466 | green |
   | probe 7b | 2 | bb5a55bd | red |
   | probe 8a to 8d | 1, 3, 3, 4 | | green |

   With the lane runs below, seat 2 was red 8 of 8 and seats 1, 3 and 4 green 7 of 7. On seat 2 the fragment beam and
   `lagrange_resource.app` held `repo: Lagrange.Platform.TestRepo`; a minimal resource using the fragment failed to
   compile there and compiled on the other seats. spark 2.7.10, ash 3.38.1, ash_postgres 2.15.2 on every seat; beam md5s
   differ per seat, so they are not a health signal.
2. Lanes held by it, each with `precommit: 1 failed, 0 skipped: gettext`: onetrainscr-1126 gate 1 (seat 2, 03:47Z) and its
   probe (seat 2, 03:52Z); msgcheck-1126 gates 1 and 2 and the rerun of gettextfix (seat 2, tree 1cffb3d7, 11:33Z);
   supersede-1126 (seat 2, 09:57Z); rehmerge-1126 (11:32Z, seat not kept in its report; its plumbing probe on a
   `packages/gatehouse/lib` comment edit was red the same way while a root `mix.exs` edit was green). Each lane's report
   called it a base red, and none was pushed or queued on it.
3. The orchestrator cleared `packages/*/_build/test` of seat 2 by hand under its seat lock after gettextfix-1126; this
   change replaces that bridge.
4. Side finding, unverified: deps/gettext 1.0.2, lib/mix/tasks/gettext.extract.ex, `force_compile/0`, runs
   `Mix.Task.run("compile", ["--force-elixir"])` for Elixir 1.19.3 and later, and the hosts run Elixir 1.20.4, whose Mix
   lib shows no `--force-elixir` switch (gettextfix-1126 searched it). If so the extract's compile may be weaker than the
   library expects. It does not explain the seat split and is not acted on here.
5. Search of `openspec/changes` on origin/main c3244c4bb (status draft, streams gates and host) and
   `mix gatehouse.openspec.related "lane gate seat health persisted build quarantine"`: no open draft covers seat health.
   Nearest: `seed-each-lane-gate-seat-from-a-warm-build-of-main` (approved, root build only),
   `rebuild-a-package-builds-dependents-when-the-lock-moves` (draft, testing, lock moves only),
   `name-the-failing-tests-of-a-seat-red` (approved, names tests, not seats).
