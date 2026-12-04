# Gatehouse.Seat

The one seat a machine admits gate runs through. Every product and worktree
of an account takes a share of the same capacity before a gate run starts,
so two cold compiles of two products do not overload one machine.

A share has a CPU and a memory part. The memory is the median of the last
three measured peaks of the rung, times 1.5, else a default. A share is a
listening loopback port of the holder's process, so a killed holder frees
it with no cleanup.

```elixir
opts = [cpus: 8, memory_gb: 16]
request = Gatehouse.Seat.request("prepush", :heavy, opts)
{:ok, holder} = Gatehouse.Seat.take(request, opts)
# ... run the gate ...
Gatehouse.Seat.release(holder, 0)
```

`Gatehouse.Seat.status/1` lists the holders and each waiter's place, share
and the dimension it is short of.

The package has no dependencies, so it builds as a Mix archive that loads
before any project compiles.

A gate alias takes its share with the door before anything compiles:

```elixir
precommit: ["gatehouse.door precommit", "gatehouse.run precommit"]
```

`mise install` builds and installs the archive at this checkout's
version; without it, or at another version, the door warns once and
the run goes on unseated.
