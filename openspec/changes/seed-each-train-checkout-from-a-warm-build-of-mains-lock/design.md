## Context

`coding-loop/FR-852` forms a train in its own worktree, runs the cheap
check, the rehearsal set of `coding-loop/FR-870`, the approval commits
and the prepush. Until the lander runs trains, a bridge script on the
lander host does the same steps; it copies `deps/` and `_build` from one
long-lived clone, relocates them and runs `deps.get`. That clone was
built at a lock before the ash 3.38 bump, so every train recompiles
every dependent of ash. `Lagrange.Loop.Warm` (`coding-loop/FR-446`)
already keeps seeds per lock key for loop slots, and `coding-loop/FR-548`
keeps a warm clone at main's lock for `lane.new`.

## Evidence

Train38, 2026-11-26 (trainq event lines and the train's log files on
the lander host, times UTC):

| step | from | to | seconds | compile |
|---|---|---|---|---|
| cheap check | 02:34:34 | 02:48:38 | 844 | 651 s, dev env, cold |
| rehearsal set | 02:48:38 | 03:01:45 | 787 | cold, 172 compile lines, `+S 2` |
| first approval | 03:01:58 | 03:13:02 | 664 | 3890 files, dev env |
| three more approvals | 03:13:02 | 03:15:45 | 163 | none |
| lander `openspec.check` | 03:15:45 | 03:28:15 | 750 | 3908 files, test env; 290 s of check steps |
| gate host prepush | 03:28:17 | 03:41:58 | 821 | warm seat |

The deps step of the train printed `Updating ash`, `spark`, `reactor`
and `db_connection`: the seed's lock lags main. Train39 (03:42:02 to
05:21:37) compiled 812 s in its cheap check. Of 67 min, about 29 min is
compile on the lander host; the gate host prepush is 13.7 min.

Train39 (lander log mtimes and event lines, UTC): GATING 04:11:14, last
approval 04:25, lander `openspec.check` to 04:39:38, gate host prepush
04:39:40 to 05:21:37. Both trains: from GATING to the gate host's first
line, 26.5 min (train38) and 28.4 min (train39) on the lander host.
Both deps logs (`train38-1126-deps.log`, `train39-1126-deps.log` in the
bridge's directory) print the same four `Updating` lines, and both
build copies report `relocated=18 partial=0`: the copy is relocated but
built at the old lock.

Lane trainspeed-1126 (2026-11-26, report `~/orch/trainspeed-1126.md`)
notes the same gap: "lgtrain.sh itself copies `_build`, runs deps.get,
the approvals and a full `mix openspec.check` on 130 inside the
measured gate 40 min"; its own warm copy covers only the cheap check's
fallback on 130.

## Decisions

**D1. Seed from the warm clone of `coding-loop/FR-548`, keyed like
`coding-loop/FR-446`.** The key is the lock bytes, the Elixir and OTP
versions and the configs, so a seed is reused only where it is valid.
Alternative: keep one train worktree alive between trains and fetch into
it. Rejected: a red train leaves a dirty tree, and a worktree per train is
the shape `coding-loop/FR-852` already records.

**D2. Both envs.** The approvals compile in `dev` and the lander's
`openspec.check` in `test`; the seed carries both `_build/dev` and
`_build/test`, relocated as one copy.

**D3. Refresh before use, never fall back to a stale seed.** A stale seed
costs a full rebuild in every train; one refresh costs it once per lock.

## Risks

- A copied `_build` holds absolute paths in its manifests; the copy is
  relocated (the bridge does this today) or a recompile can delete the
  source's beams. The seed is read-only to the train.
- Disk: two envs of the seed are about 1 GB per lock key; old keys are
  pruned with the warm store's existing rule.
