## Evidence

- gate@178, 2026-12-19: `~/.config/systemd/user/lagrange-loop-resher.service.d/60-resher-runtime.conf`
  set `LAGRANGE_PATH=~/.local/share/lagrange/resher-3bd1bf0846` and
  `MIX_BUILD_ROOT=~/rs2238/live3bd`. RESHER's `mix.lock` pinned fba7798f39
  from 02:14Z.
- `~/manual/rt-fba.sh` (the hand switch): `git archive` of fba7798f39 into
  `resher-fba7798f39`, `cp -a --reflink=auto` of the old build root,
  `mix compile` with both, `sed` of the drop-in, `daemon-reload`, restart.
- `Lagrange.Loop.Pin.running/2` read the pin from the checkout's `mix.lock`.
  Under the drop-in it answered fba7798f39 while the BEAM ran 3bd1bf0846, so
  `Pin.advance/4` saw no gap. Its `deps.get` and exit 75 would have restarted
  onto the same drop-in anyway.
- `Lagrange.Loop.Refusals` keyed a refusal by change, kind, change tree and
  reason shape: nothing about the code that refused it.

## Decisions

- D1: Which watches switch. Only a watch whose `LAGRANGE_PATH` is named
  `<checkout>-<hex>`, the shape the hand copy already had and the switch
  writes. A developer's framework checkout in `LAGRANGE_PATH`, or a test
  seat's, keeps the old reading of the lock, so no watch starts copying
  under a person who points it at their own tree. A watch without
  `LAGRANGE_PATH` keeps `mix deps.get` and exit 75, which already runs the
  pinned code from `deps/`. Making every unit run a copy was rejected: it
  would change every host for no fault seen.
- D2: The step lives in the existing pin move (`Pin.advance/4`, default of
  its `:deps_get`), so the checkout's rewind, the `pin:` item, the restart by
  exit 75 and the guard against a restart onto the same pins
  (`coding-loop/FR-2258`) all hold unchanged. The restart is the unit's
  `Restart=on-failure` after `daemon-reload`, so the loop units, which are
  their own transient units, keep running.
- D3: The copy is a shallow git checkout (`fetch --depth 1 URL SHA` from the
  lock's URL, as `PinWatch` fetches), so its commit reads back with
  `git rev-parse HEAD`. A hand `git archive` copy reads as no commit, so the
  next pin check switches it to a real copy.
- D4: The drop-in is `60-<checkout>-runtime.conf`, the hand file's name. Its
  `LAGRANGE_PATH` and `MIX_BUILD_ROOT` lines are rewritten and every other
  line is kept, so a hand line survives.
- D5: "The last two" are the new copy and the running one. Every other
  `<checkout>-<hex>` (and its `.build`, `.tmp`) beside them goes. A hand
  build root elsewhere (`~/rs2238/...`) is not touched.
- D6: The running commit reaches `status` and the brief as a `runtime`
  event, recorded only when the running commit, the base's pin or the
  settings' hash change: one read with a limit, on the
  `(repo_root, kind, inserted_at)` index, keeps the brief a function of the
  database. Its time is when the gap began, so the 30-minute item needs no
  other state.
- D7: The backoff resets by reading only the loops and `refused_start`
  events after the newest `runtime` event. Recording the code commit on each
  refusal was rejected: the runner's process may run other code than the
  watch that compares.
- D8: `mix host.converge --follow-main` is unchanged. It moves the pin, and
  the watch on the host switches at its next tick.

- D9 (lgruntime-1219): the copy is a clone with `origin` and the refspec
  `+refs/heads/*:refs/heads/*`, not a depth-1 fetch, so `mix
  lagrange.upgrade` under it finds a later ref on a branch (D3 replaced).
  Making `lagrange.upgrade` ignore `LAGRANGE_PATH` was rejected: a person
  pointing it at their own tree relies on it.
- D10: the running commit is `Lagrange.Loop.Build.commit/0`, the framework
  checkout's `HEAD` at compile time, recompiled by `__mix_recompile__?/0`
  when that `HEAD` moves. A lock without a git `lagrange` is in step.
- D11: a first copy is made only for a unit converge or a person declared
  with `60-<checkout>-runtime.conf` (D1 kept: no unit starts copying by
  itself). Converge removes other `60-` files and names unknown ones in its
  output rather than failing the converge (the user rule).
- D12: the unit is `/proc/self/cgroup`'s, read by `ServiceUnit.own/0`,
  which the watch's own kill already used.
- D13: git calls are bounded with coreutils `timeout` (absent: unbounded,
  as before), 120 s for network verbs and 600 s otherwise; a long local
  `worktree add` stays inside the bound.
- D14: a failed switch prunes the new copy too: the next tick fetches it
  again, which keeps the share at two copies per checkout at most.
- D15: the switch runs `mix lagrange.loop migrate` (new, the start's
  `migrate_pending!` alone) with the new copy before the drop-in moves.

## Risks

- Retention prunes a `runtime` event older than its window. The next tick
  records it again, which restarts the gap clock and ends running backoffs
  once.
- The first tick after this lands records the first `runtime` event, which
  ends every running refusal backoff once.

## Forward review

### Related changes

`heal-the-loops-own-stalls` (`coding-loop/FR-10183`) made the refusal this
fault kept running into a notice; this change makes the watch run that code
once its pin names it. `keep-a-products-newer-lock-entry-on-a-pin-bump`
moves the pin; this change follows the moved pin on the host.
`restart-the-watch-whoever-moves-its-checkout` (`coding-loop/FR-1940`) and
`put-the-watch-checkout-back-on-its-base` (`coding-loop/FR-2258`) wrote the
`Pin` paths this change reuses; only their gate tasks are open.
`read-newer-loop-settings-without-holding-the-watch` (`coding-loop/FR-1990`)
will change `Pin.settings/3`, which this change does not touch, and
`keep-the-loop-checkout-ready-before-a-command-runs` (`coding-loop/FR-741`)
stubs `:deps_get`, whose seam this change keeps. No open change touches
`Refusals.held/3` or the runtime drop-in.

### Options

Two-way door: a revert restores the lock reading and the `deps.get`. The
alternatives were a copy for every watch (rejected, D1), a per-refusal code
stamp (rejected, D7), and a converge step in `mix host.converge
--follow-main` (rejected, D8: the converge does not run when another path
moves the pin).

### Load and time budget

Each watch tick adds one limited read of `events` on its index, one read of
the open items, and, only on a change, one insert. A switch costs one
shallow fetch, one reflink copy of the build root and one incremental
compile: the minutes the hand switch took, now taken before the restart
rather than after.

### Complexity

One module of about 200 lines and small edits to five others.

### Resource bounds

At most two copies and two build roots per checkout on disk. One `runtime`
event per change of the running commit, pin or settings, pruned by
retention.

### Recursion and re-entry

A switch to a copy that already holds the commit skips the fetch, and an
existing build root is not seeded again. A restart onto the same two pins is
still held by `coding-loop/FR-2258`.

### Failure and degraded mode

A failed fetch, compile or reload leaves the drop-in and the running watch
as they were. The checkout moves back and the `pin:` item names the
output's tail. The `runtime-lag` item asks the orchestrator after 30
minutes.

### Security and tenancy

Writes only under the account's own share directory and its user systemd
configuration; fetches only the URL the product's lock names.

### Public interface

`mix lagrange.loop status` gains a `platform:` line and `--json` a
`platform` object; the brief's header gains the same line.

### Observability

The `runtime` events, the `platform:` line and the `runtime-lag` item.

### Second and third step

The host role could write the first runtime copy and drop-in for a new
watch, so that every product host runs a copy. `mix host.converge
--follow-main` could wait for the host's `platform:` line to meet the new
pin.
