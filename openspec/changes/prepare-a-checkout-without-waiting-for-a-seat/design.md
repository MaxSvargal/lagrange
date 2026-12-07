## Context

See proposal.md, Why. Three earlier mechanisms meet here: the slot preparation of `coding-loop/FR-446` to `FR-451`, the shim of `coding-loop/FR-1919` that sends every mix command to a check host's seat, and the build-lock report of `coding-loop/FR-509`. The shim came last, and the preparation never learned that its mix commands now run elsewhere.

## Evidence

Where a preparation's 531 s go, from the code on `baca39ef6` and the rows the orchestrator read on 178. The `prepared` rows hold only the total wall and CPU, so the split by step is read from the code. `coding-loop/FR-2129` records it from now on.

| Part | What it does on 178 | Cost |
|---|---|---|
| `git worktree` switch, salvage, seed copy (`Lagrange.Loop.Worktree.slotted/5`, `Lagrange.Loop.Warm.seed_slot/3`) | local, hard links | seconds; this is the 5.7 s CPU's share with the bundles |
| `mix deps.get` (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex`, `@prepare`) | a shim run: bundle, ssh, wait for a seat (exit 75 then a poll every 15 s, `LAGRANGE_MIX_POLL_S`), the seat's own deps refresh, run, tar back | one seat queue wait |
| `mix compile` | as above; the build stays in the seat | one seat queue wait plus the seat's compile |
| `mix gatehouse.githooks` | as above; `core.hooksPath` is set in the seat's clone, not here | one seat queue wait |
| the ready check, `mix deps.loadpaths --no-compile` (`Gatehouse.OpenSpec.WorktreeReady`) | as above; on a failure, `mix deps.get` and the check again | one to three seat queue waits |

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:9-14`: the work tree goes to the seat, "`_build` and `deps` never", and back come only the files the command changed. A preparation's deps and build therefore never reach the slot.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:2092-2112`: the seat fetches deps for the checkout's `mix.lock` before every run, and a failed fetch is `seat N of REPO is not ready`, exit 75, after the seat took the run. Through the ready check that becomes `{:error, {:not_ready, line}}` at the slot take.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:453-497` on `baca39ef6`: every `mix lagrange.loop` of a tree runs on `build-<tree>-<env>` with `MIX_BUILD_PATH` there. The real mix runs its deps check under that path's lock before it finds the task. `Lagrange.Loop.BuildLock.report/3` prints the holder of that lock.
- 54% of coder turns made no edit, and the first edit of the top sessions came after round 7 to 82 (M4). A turn on a slot that waited 531 s is a turn that started late.

## Decisions

- **D1. Run nothing rather than run it faster.** Each of the preparation's mix commands on a shim host buys nothing the slot keeps, so the right number of round trips is zero. A cheaper seat class or a parallel send would keep a mechanism that does no work.
- **D2. One test of "this host's mix is the shim".** `Lagrange.Loop.Worktree.seat_built?/1` resolves the executable through its links and compares the name, as `Lagrange.Loop.Gate`'s bundle route already did (`coding-loop/FR-764/S4`). The gate now calls it instead of its own copy. No setting and no environment switch: the host's `PATH` is the fact.
- **D3. Not ready is the seat's to repair.** The seat already refreshes its deps per `mix.lock` before each run (`deployment/FR-1619`). The slot has no deps of its own to repair, so a ready check here would only test a seat, in a queue.
- **D4. The shim's VM skips the deps check, for every loop command.** The build is keyed by the work tree's tree and compiled by the seat for that tree and env, and its deps are keyed by `mix.lock`. A deps check can only find mtime noise, and running it takes the lock every VM of the tree shares. A read-only list in the shim would be a second copy of `Lagrange.Loop.MixAlias`'s list. Skipping the check for all keeps one source of truth and frees `run` and `watch` starts too.
- **D5. `mix do deps.loadpaths ... + ARGS`.** Mix runs a task once per VM. When `lagrange.loop` then asks for `deps.loadpaths`, the task has already run with `--no-deps-check`, and `app.config --no-compile` finds the paths loaded.

## Expected numbers and how the metrics show them

- `prepared --days 2` on 178: wall median from 531 s to under 60 s and 90th percentile from 1949 s to under 180 s. The rest of the wall is the slot wait and the seed copy, both local. `without a mix command: N` equals `prepared: N`.
- The fixtures show it: `coding-loop/FR-2129/S1` records 520 s over the three steps with a stub that costs 500 s to compile and 10 s for each other step. `coding-loop/FR-2128/S1` records 0 s and no mix command on a shim host with the same stub.
- `harness not_ready (dependencies)` alerts from a slot take: 4 to 0. The seat's own not-ready answer stays, on the run that meets it.
- `status`, `metrics` and `inbox` on 178 print no `waiting for the build lock` line.

## Risks / Trade-offs

- [A shim build missing an app it needs] -> the command fails at once, naming the module. Before, the deps check would have compiled it in the shared build under the lock. The build is the seat's compile of that exact tree, so a gap is a seat bug that shows rather than one that gets hidden.
- [`mix do` reads `+` as its separator] -> a loop argument that is a bare `+` would split the command. No loop command takes one.
- [A building host whose `PATH` has the shim] -> it prepares nothing here, which is right: its mix builds on a seat.

## Forward review

### Related changes

- `build-and-test-only-on-the-check-host` (`coding-loop/FR-1919`): narrowed; a slot's preparation runs no mix command rather than running on a seat.
- `keep-the-loop-checkout-ready-before-a-command-runs`: overlaps on the build lock of a loop checkout. On a shim host this change removes the lock from the VM's path; that change's tasks remain for building hosts.
- `share-one-read-only-dependency-build-across-slots`, `seed-every-env-a-slot-compiles`: untouched; they concern building hosts.

### Options

Two-way door: reverting the three edits restores the round trips and the deps check.

### Load and time budget

Less than today: four to six seat runs fewer per slot take, and no deps check per loop VM start.

### Complexity

A link walk of at most 8 hops per preparation; a map of step walls per event.

### Resource bounds

`steps_ms` holds at most the 3 fixed steps plus the product's `prepare:` list per event.

### Recursion and re-entry

None.

### Failure and degraded mode

A seat whose deps fetch fails answers `seat N of REPO is not ready` on the run that meets it, as it does today (`deployment/FR-1619`); the slot take no longer fails on it. A shim build missing an app fails the loop command at once, naming the module.

### Security and tenancy

None: no account, key, path or tenant changes; the shim's argv gains two Mix tasks of the same build.

### Public interface

`Lagrange.Loop.Worktree.seat_built?/1` (new); `prepare/2` takes `:mix`; the `prepared` event gains `remote` and `steps_ms`, the report `steps_median_ms` and `remote`, the CLI two lines. Compatible: older events read as no steps and not remote.

### Observability

`mix lagrange.loop prepared` prints each step's median and `without a mix command: N`; `--json` carries `steps_median_ms` and `remote`.

### Second and third step

Second: the warm seed on a shim host (`Lagrange.Loop.Warm`) does work no slot uses there; a follow-up may skip it the same way. Third: the gate's local ready check (`Lagrange.Loop.Gate`) on a shim host tests a seat through the shim; it may follow `seat_built?/1` too once its retries are measured.
