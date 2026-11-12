## Context

`Gatehouse.HeavyRun` (`testing/FR-935`) already holds the machine with
listening loopback ports: the kernel frees a port when its holder dies, a
record beside it names the holder, and a child finds its parent's seat
through an env token. `testing/FR-901` caps the test lanes of every run
the same way. What neither reaches is the start of a gate run: Mix compiles
every stale dependency before it can load `mix gatehouse.run`, so nine
lanes compile at once before any of them reaches a lock, and a light run
takes no seat at all.

`priv/mix/step_alias.exs` shows how a project runs Gatehouse code before
its dependencies compile: `mix.exs` requires a stdlib-only file from the
package and uses its alias functions.

## Decisions

### D1. The slot is taken in the alias, before Mix compiles

`packages/gatehouse/priv/mix/gate_slot.exs` defines `Gatehouse.GateSlot`
with stdlib calls only. A project's `mix.exs` requires it and wraps an
alias: `precommit: GateSlot.alias("gatehouse.run precommit")`. The alias
function takes a slot, then calls `Mix.Task.run/2` on the wrapped task
with the alias's arguments appended, so `mix precommit --all` keeps its
flags. An alias of the same name as a task (`openspec.check`,
`gatehouse.handback`) runs the task, since Mix runs an alias once per VM.

Rejected: taking the slot in `Gatehouse.Gates.main/3` or in the mix tasks.
They run after Mix compiled every stale dependency, which is the thrash
the owner saw, and the gatehouse suite calls `Gates.main/3` directly, so
its tests would queue for the machine's real slots.

### D2. A slot is a loopback port, as a heavy-run seat is

The process running the alias listens on `127.0.0.1:<port>`; a free slot
is a port it can bind. The kernel frees it when the process exits, raises
or is killed, so there is no daemon, no lock file to clean and nothing to
kill. The slots are the ports from `GATEHOUSE_HEAVY_PORT` (47047) less 100
downwards, clear of the heavy-run seats below 47047 and the lane slots
above it, and moved with them by the same variable in tests. A JSON record
`$XDG_STATE_HOME/gatehouse/gate-<port>` names the holder's label, pid and
directory for a waiter; the port alone decides. `flock(2)` would do the
same, but Erlang has no flock, and the port is what `HeavyRun` already
uses.

A port that cannot be bound for any reason but "in use" prints one line
and runs the command without a slot (the user rule: a scheduling aid that
cannot work never blocks a person's run).

### D3. The pool size

`GATEHOUSE_GATE_SLOTS` when it is a positive integer; otherwise
`max(1, min(schedulers / 4, free_bytes / 6 GiB))`, with free memory read
as available memory (macOS free, inactive, speculative and purgeable
pages from `vm_stat`; Linux `MemAvailable`), and the schedulers alone when it
is unknown. It is read again on every look for a slot, so a pool shrinks
while memory is short and grows back.

- **Schedulers over 4.** One precommit already runs its steps side by side
  and sizes them by `Gatehouse.Budget`; a compile alone keeps about four
  schedulers busy. On the owner's Mac (14 schedulers) that is 3.
- **6 GiB a run.** A precommit's VMs peaked at about 10 GB resident for
  nine runs on 2026-11-10, a little over 1 GB a run on average, but a
  run's peak is its compile and test VMs together, and
  `Gatehouse.Budget.reserve/1` keeps a tenth of the machine free. 6 GiB
  keeps three runs' peaks inside the 17 GiB the Mac had free.
- At least 1, so a machine short of memory still runs one gate at a time.

The variable is read in `Gatehouse.GateSlot`, not `Gatehouse.Config`:
the alias runs before any `lib/` module is compiled or loaded.

### D4. Heavy commands leave one slot

A heavy command (`mix prepush`, `mix test.lanes`, `mix gatehouse.handback`)
then waits for the heavy-run seat (`testing/FR-935`), which may take an
hour behind another prepush. Holding a slot while it waits would let a
few hand-backs block every precommit. So a heavy command takes only the
pool's first `count - 1` slots when the pool holds two or more; a light
command takes any. With one slot, both share it.

Lock order is always gate slot, then heavy seat. A process inside a heavy
run (`GATEHOUSE_HEAVY_RUN` set) takes no gate slot, so a seat holder never
waits for a slot, and no cycle forms with a precommit that asks for a turn
(`HeavyRun.turn/2`) while it holds a slot.

### D5. Nesting and the wait line

A holder exports `GATEHOUSE_GATE_SLOT=<port>:<token>` and writes the token
into its record. A command that finds the variable, the same token in the
port's record and the port still bound runs at once and takes no slot:
`mix lagrange.land`'s `mix precommit` and the `openspec.check` step a
precommit runs, for example. A process its dead holder started finds
another token there or a free port, and queues.

A waiter prints one line, `gate slot: <label> waits, all <n> held:
<label> (pid <pid>, in <dir>); ...`, then retries every 500 ms with no
time limit and says nothing more.

### D6. The repository's commands

Light: `precommit`, `test.affected`, `test.contracts`, `test.tiers`,
`test.live`, `openspec.check`. Heavy: `prepush`, `test.lanes`,
`gatehouse.handback`. `mix lagrange.land` takes none itself; the `mix
precommit` and `mix openspec.check` it starts take theirs, so it holds
nothing while it fetches and merges. The lane sets become alias rows
(`gatehouse.lanes --set contracts`) and `lane_set/2` is deleted.

## Risks

- A plain `mix test` in a package takes no slot; agents iterate with it.
  Wrapping each package's `test` alias is a follow-up if it thrashes.
- A product on an older gatehouse, or one that has not wrapped its
  aliases, takes no slot and is not counted.
- Free memory on macOS counts inactive and purgeable pages, which the
  kernel may not give back at once, and purgeable pages may already be among
  the inactive ones; the pool can be one too large under file-cache pressure.

## Measurement

Four simultaneous `mix precommit --base origin/main` on one tree (lane
`gate-slots`, 2026-11-10, 14 schedulers, 36 GiB, other lanes running),
started together, each timed from start to exit. Every run exited 0.

| Round | Load (1 min) at start | `GATEHOUSE_GATE_SLOTS` | Pool | Runs (s) | Round wall (s) |
|---|---|---|---|---|---|
| cold `_build` | 68 | 4 | 4 | 735, 736, 746, 751 | 751 |
| warm `_build` | 33 | unset | 3 | 200, 201, 203, 311 | 311 |
| warm `_build` | 27 | 4 | 4 | 123, 123, 124, 124 | 124 |
| warm `_build` | 36 | unset | 2 | 85, 87, 143, 144 | 144 |

The first pair is confounded: the machine's load halved between the rounds
and the first round compiled the tree. The second pair is like for like:
with a pool of 2, two runs finish in 86 s instead of 124 s and the queued
two in 144 s, and the round takes 16% longer than with no queue. The gain
is the first results sooner and a bounded load, not a shorter round, on a
warm tree. Whether the queue also shortens a cold round under memory
pressure is not shown: the cold pair changed load and cache together.
