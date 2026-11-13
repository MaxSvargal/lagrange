# SCR-001: two of the named hand stopgaps are already gone, and three unnamed ones remain

Status: accepted

Recommended: rescope tasks 1.1 and 1.2 to verification, and add tasks 1.4 and 1.5 for the hand-written loop unit, the failed orphan units and the scratch scripts.

## Trigger

Signature: stale-premise
Criterion: `tasks.md` 1.1 and 1.2 of this change, and its Why paragraph
Iterations affected: 0 (found by a read-only inventory of `130.17.17.61` on 2026-11-13)
Cost to date on this criterion: $0.00

## Current text

Why: "a hand-made bwrap AppArmor profile at `/etc/apparmor.d/bwrap`, apt-installed `socat` and `docker-buildx-plugin`, and a hand-installed `phx_new` archive."

Tasks 1.1 and 1.2 expect a converge to replace each of these and then remove the hand copies.

## Why the tasks cannot be done as written

The inventory shows:
- `/etc/apparmor.d/bwrap` does not exist. `lagrange-loop-bwrap`, `lagrange-loop-unshare` and `rootlesskit` exist, headed "Managed by ops/ansible" (roles `confinement` and `loop_host`).
- `socat` 1.8.0 and `docker-buildx-plugin` 0.38.1 are installed, and `phx_new-1.8.16` is in `dev1`'s mix archives.

So there is no hand profile for a converge to replace, and a diff-and-remove step has nothing to remove. Meanwhile real stopgaps stand outside the tasks: a hand-written user unit `lagrange-loop-resher.service` with a drop-in `20-row-env.conf`, two failed orphan units, and hand scripts in `~/scratch`.

## Fault layer

Tasks (`tasks.md`). The proposal's intent holds; only its inventory is out of date.

## Proposed replacement

`tasks.md` section 1 becomes:

- 1.1 (attended, `{person: machine}`) Run `mix host.converge --check --host loop`. Verify: the probe rows for the bwrap profile, `socat`, `docker buildx` and `phx_new` are green for `dev1` and `dev2`, no hand profile file remains under `/etc/apparmor.d`, and the check reports no change. {no-behavior: a reviewed check}
- 1.2 (attended) Run `mix host.converge --host loop`. Verify: a second converge reports no change (idempotence). This replaces the old 1.2 and 1.3.
- 1.4 Bring `lagrange-loop-resher.service` and its drop-in `20-row-env.conf` under the `loop_host` role, whose units are role-rendered. Verify: the role's rendering equals the live unit and drop-in, or the task states each difference and why it is kept or dropped, and a converge `--check` shows no change for both. Remove the failed orphans `lagrange-green.service` (not-found) and `lagrange-loop-manual-08.service` (failed) through the role's `retire` tasks or the loop CLI, never by hand. Verify: `systemctl --user --failed` lists neither.
- 1.5 Remove `~/scratch/*.sh` and the `reh-*` directories from `dev1`, once each job has a platform command. Verify: a table in the task lists each script and its replacing command, and `ls ~/scratch` shows none of them:
  - `reh-*` (rehearsal): the loop's rehearsal command.
  - `chain-*` (batch landing chain): the loop's batch landing command.
  - `fixpg-repro*` (the PostgreSQL pin repro): the test tier command that reproduces the pin.
  - `resher-pp.sh` (RESHER prepush): `lagrange-prepush` for the RESHER mirror.
  A script whose job has no platform command yet stays, and a draft change for the missing command is written first. The exact command names are filled in by the lane that picks the task up.

Task 2.1 keeps its text.

## Behavior change?

**NO**

No requirement changes. The Why and Non-Goals paragraphs are corrected to match the inventory; `skip_specs` stays true.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml: none
- [ ] specs: none
- [x] tasks.md (section 1) and proposal.md (Why, Consumers)
- [ ] tests: none

## Alternatives considered

- Leave tasks 1.1 to 1.3 and fold the new work into `converge-a-loop-host-in-one-command`. Rejected: that change's lane is landed in the base, and its loop-unit work is out of its scope.
- Delete the scratch files now by hand. Rejected: every host step goes through the platform, and some scripts have no replacing command yet.

## Decision

By: orchestrator (standing permission; the owner approved the attended converge window on 2026-11-13)
Date: 2026-11-13
Rationale: the inventory shows two stopgaps already replaced by roles; the tasks now verify that and retire the hand unit, orphan units and scratch scripts.
