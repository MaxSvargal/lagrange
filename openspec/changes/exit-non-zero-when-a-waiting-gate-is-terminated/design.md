## Context

See proposal.md, Why. Erlang's default for SIGTERM is `init:stop/0`, which ends
the VM with status 0 after a graceful shutdown.

## Decisions

- **D1. Handle the signal in the gate entry.** `:os.set_signal(:sigterm, :handle)`
  and an `:erl_signal_server` handler that calls `System.halt(143)` after the
  seat or ticket is released. Alternative: a shell wrapper translating the
  status. Rejected: every caller would need it.
- **D2. The message names the phase** (waiting or running), so a log reader
  can tell a run that never started from one cut short.

## Risks

A handler that halts before a step child is stopped leaves the child to its own
process group; reaping it is the other change's job.
