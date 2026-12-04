## Context

The sharing task of `deployment/FR-264` (design D8 of
`spread-turns-over-one-loops-accounts`) runs as the owner over the directory
that holds the checkouts, `~/loops` on dev1. Today it is one guard `find`
with the union of the `deployment/FR-414` tests and, when the guard finds an
entry, five more `find` passes over the same tree, one per kind of repair
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:150-155`).
`share-only-what-drifted-in-a-loop-host-converge` (approved,
`deployment/FR-524` to `FR-526`) runs the task once per account, prunes the
inside of the loop's trees, and moves it after the restart. It keeps the
script body, so after it lands a drifted tree is still read six times, and
the slot share of `deployment/FR-525` uses the same guard-then-repair order.

The guard fires on nearly every converge because the host keeps writing
entries that fail the test. Design D8 of
`spread-turns-over-one-loops-accounts` says "Loop units run with
`UMask=0002` and the turn with `umask 002`, so both uids keep writing each
other's files". That holds for the loop unit
(`packages/lagrange_loop/lib/lagrange/loop/service_unit.ex:90`) and a pool
turn (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:26`), but not
for the other writers:

- the converge itself: `sudo` resets the umask to `0022` (MEASURED below),
  and `lagrange-as` sets none
  (`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:79-84`),
  so the checkout's setup and detach write `0644` and `0755`;
- every `systemd-run --user` service unit: it starts with the user
  manager's umask, not the caller's. `lagrange-lane-gate` sets `umask 002`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:824`)
  for its own git commands, but the run unit it starts
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:868`)
  runs `mix deps.get` and the gate without it. The rehearsal unit
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:86`)
  and the heavy-run unit
  (`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:47-57`) are
  the same. `lagrange-prepush` sets `umask 002` inside its unit's script
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:525`),
  so it is already right.

`share-only-what-drifted-in-a-loop-host-converge` design D4 names the
`lagrange-as` gap and accepts it as harmless for turns. It is not harmless
for the walk: every entry the converge's own setup writes is a repair the
same converge then makes.

## Goals / Non-Goals

Goals: a converge reads the shared tree once, whether or not anything
drifted, and writes only the entries that fail the test; the loop host's
own writers stop creating such entries.

Non-goals: see the proposal.

## Decisions

### D1. One walk with the union test and a repair per match

```
find "$shared" -user "$me" ! -type l \( <FR-414 union> \) -exec sh -c '
  g=$1; shift
  chgrp -- "$g" "$@" || exit 1
  chmod g+u -- "$@" || exit 1
  for e do [ -d "$e" ] && chmod g+s -- "$e"; done
  for e do printf "repaired: %s\n" "$e"; done' sh "$grp" {} +
```

`<FR-414 union>` is the guard's predicate as it is today, after any prune
`deployment/FR-524` adds. Only matches reach the `-exec`, in batches of
thousands, so the cost is one walk plus one `sh`, one `chgrp` and one
`chmod` per batch of offenders.

- `chmod g+u` (GNU coreutils) adds to the group exactly the bits the owner
  has, which is the union of today's `g+r`, `g+w` and `g+x` passes. It is
  additive: a group bit the owner lacks is kept, as today.
- `g+s` goes only to directories, as today's `-type d` pass. A file never
  gets set-group-ID.
- `chgrp` before `chmod` inside one batch: a non-root `chgrp` of a file
  clears its set-user-ID and set-group-ID bits, and a directory must be in
  the loop group before its set-group-ID bit means anything. The separate
  `-exec ... +` clauses of a single `find` flush their batches in no fixed
  order, so the order is kept inside one `sh`.
- `chgrp` to the group an entry already has is a no-op for the mode, so a
  match that failed only a mode test still gets the one `chgrp`; that costs
  nothing worth a second predicate.
- An entry that passes the test is not touched, so its change time stays.
  The prototype on 2026-11-23 (Evidence) showed exactly that.

The script runs under `bash` with `set -o pipefail` and its output goes
through `awk`, which passes the first 20 `repaired:` lines and prints one
`changed: <n> entries shared with <group>` line. `find`'s status survives
the pipe, so the failure handling of `deployment/FR-526` (a `warning:`,
the play goes on) still sees a failed `chgrp`.

The slot share of `deployment/FR-525` runs the same script file with the
slot as `$shared` (task 1.2), so there is one copy.

Alternative rejected: keep the guard and run one repair walk after it.
That is two walks of a drifted tree instead of one, and a clean tree is
read once either way, so the guard buys nothing.

Alternative rejected: `chmod -R g+rwX` and `chgrp -R`. They write every
entry, which moves every change time and costs a write per inode, and `X`
differs from today's owner-bit rule.

### D2. Writers get umask 0002 at the source

- `lagrange-as` runs the command under `umask 0002` when the account's
  primary group has the account's own name, the user private group rule
  `login.defs` applies with `USERGROUPS_ENAB yes`. Under that rule a file
  outside a set-group-ID directory is group-writable only by the account
  itself, so nothing widens. An account whose primary group is shared
  (`deployment/FR-076/S1`'s case) keeps the umask it was given. The umask
  goes into the `sh -c` prelude that already sets `PATH`, so both branches
  and `-s` get it.
- Each `systemd-run --user` call that starts a service unit for the owner
  gets `--property=UMask=0002`: the lane gate's run unit and its detached
  entry unit, the rehearsal unit, the prepush unit (already right inside,
  set for one rule everywhere), and `Gatehouse.HeavyRun.Queue.Runner`'s
  unit. A `--scope` call keeps the caller's umask and needs nothing.
- Each unit template the `loop_host` role writes under the owner's
  `~/.config/systemd/user` with a `[Service]` section gets `UMask=0002`,
  as `Lagrange.Loop.ServiceUnit` already has.

`deployment/FR-264`'s design D8 asks for exactly this end state, so the
change does not widen what is shared; it removes the writers that
contradict it.

### D3. What still drifts

A person's own shell as the owner. On these hosts `login.defs` gives a
user private group umask `0002` too (Evidence), so only a hand `umask 022`
or a tool that sets its own mode drifts. The walk repairs those at the next
converge, and the slot share at the next pool take.

## Evidence

MEASURED 2026-11-23, 130.17.17.61 (16 cores), as dev2 reading dev1's tree
through `sudo -n /usr/local/bin/lagrange-as -n dev1`, every `find` under
`nice -n 19`. Load average 45 to 55 during the runs. The converge's own
sharing tasks walked the same tree at the same time, so each figure is a
walk under that contention.

| What | Figure |
|---|---|
| Entries under `/home/dev1/loops` (`find \| wc -l`) | 9,131,257, walk 611 s |
| Entries the owner owns that are not links (the share's scope) | 8,772,968, walk 424 s |
| Today's guard (`-print -quit`) with drift present | stopped after 5.9 s at `resher/openspec/changes/217-raise-lagrange-pin-for-seat-routing/contract.yaml` |
| One full walk with the union test (a guard on a clean tree, and the whole of D1's walk) | 429 s, 60 entries matched |
| The 60 matches | all already in group `resher`; 44 files `0644`, 6 files `0755`, 10 directories `2755`; 54 written at 12:38:53 in the `resher` checkout (`openspec/`, `mix.exs`, `.gatehouse.exs`, `docs/`, `test/`), 4 under `lagrange.loop/staging`, 2 under `_loop/slots` |

So on dev1 one walk of the shared scope costs about 7 minutes at this
load, and today's task with drift costs a short guard plus five such walks,
each with `-exec` batches. 60 entries out of 8.8 million needed a repair.

Observed live, MEASURED 2026-11-23 with `ps` and `stat`: the same converge
updated the `resher` checkout at 12:38:53 MSK (the 54 entries above, `0644`
and `0755`, the umask `0022` of `sudo`), and its second sharing task, for
the `resher` row, started at 12:39:02. Its guard fired on those entries;
the guard, the `chgrp` pass and the `g+r` pass took until 12:56:20, the
`g+w` pass ran from 12:56:20 to 13:05:31 (about 9 minutes for one pass),
and the `g+x` pass started at 13:05:31. The converge repaired what it had
just written itself, with five walks for 60 entries.

Observed live, MEASURED 2026-11-23 with `ps` on 130.17.17.61: the sharing
task of a `loop_host` converge of dev1 (ansible `AnsiballZ_command.py`
started 11:50:56 MSK, its `sh -c grp=$1 home=$2 shared=$3 ...` child pid
2158626) was on its fifth pass,
`find /home/dev1/loops -user 1000 -type d ! -perm -2000 -exec chmod g+s {} +`,
from 12:27:15 MSK and ended between 12:34:57 and 12:35:53. The task took
about 45 minutes, of which about 36 minutes went to the guard and the
first four passes.

MEASURED 2026-11-23 on 130.17.17.61: `umask` prints `0002` in a dev2 login
shell, `0022` under `sudo -n sh -c umask` and `0022` under
`sudo -n /usr/local/bin/lagrange-as -n dev1 sh -c umask`. `/etc/login.defs`
has `UMASK 022` and `USERGROUPS_ENAB yes`. dev1's user units
`lagrange-loop-lagrange.service` and `lagrange-loop-resher.service` hold
`UMask=0002`; `docker.service`, `lagrange-green-full.service` and
`lagrange-seat-prune.service` hold none.

MEASURED 2026-11-23, prototype of D1 on a scratch tree in `/tmp` as dev2:
a file `0644` became `0664`, `0700` became `0770`, `0464` kept group write,
an executable `0755` became `0775` with no set-group-ID, directories `0755`
became `2775`, all in the target group; a clean `0664` file kept its change
time; a second run printed nothing and exited 0.

## Reuse record

- The `deployment/FR-414` union predicate, unchanged.
- The `find` wrapper and fixture converge of `loop_host_no_change_test.exs`.
- The `systemd-run` stub of the lane-gate tests.
- `lagrange-as`'s existing `sh -c` prelude; no new script.

## Enforcement

- `deployment/FR-564/S1` to `S3` and `deployment/FR-565/S4` in
  `packages/lagrange_host/test/loop_host_share_once_test.exs`.
- `deployment/FR-564/S4` in
  `packages/lagrange_loop/test/lagrange/loop/slot_share_once_test.exs`.
- `deployment/FR-565/S1` and `S2` in
  `packages/lagrange_host/test/lagrange_as_test.exs`.
- `deployment/FR-565/S3` in
  `packages/lagrange_host/test/loop_host_unit_umask_test.exs`.

## Risks / Trade-offs

- **`lagrange-as` is shared by every role.** Only accounts with a user
  private group change, and for them group write grants nothing outside a
  set-group-ID directory. Secrets are written with an explicit `umask 077`
  in their tasks, which still wins.
- **A walk that repairs while it reads.** `find` may descend into a
  directory before its batch's `chmod g+s` runs. The owner can read its own
  directories either way, and every entry under it is tested on its own, so
  nothing is missed.
- **Ordering with `share-only-what-drifted-in-a-loop-host-converge`.** If
  that change lands first, task 1.1 edits the script where it moved it; if
  this one lands first, the script stays in `repo.yml` and that change moves
  the one-walk body.
