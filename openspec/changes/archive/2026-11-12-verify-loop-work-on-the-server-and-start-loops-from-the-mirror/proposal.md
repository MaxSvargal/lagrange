## Why

A loop agent that verifies on the developer's Mac tests on the wrong kernel and competes with the owner's own work for CPU. The first prepush on the server failed after 2142 s on tools nobody had installed, which is how the server was found to differ from the Mac. A loop that starts from the Mac's checkout also starts from whatever local state it holds, not from what the mirror says is landed.

## What Changes

- **Loop agents verify on the server.** The runner's gate checks (`mix precommit`, `mix prepush`) run over SSH on the reference host for a loop whose profile names one; the coder's own `mix test` stays local. The agent sees the same output and exit code. `verify_host` is for a loop that does not run on that host, and the worktree must exist on the host at the same path, the only supported layout.
- **Loops start from the mirror branch.** A lane is created from the mirror's branch tip (fetch, then the worktree), never from a local branch, and lands back to the mirror.
- **A refusal with a fix.** A loop whose profile names a server but cannot reach it stops with the command to run, and does not fall back to the Mac.

## Non-Goals

- Moving the owner's own work to the server.
- Provisioning the server, which `converge-a-loop-host-in-one-command` owns.
- A second loop database. The host profile of `run-the-loop-the-same-on-every-host` still decides where it lives.

## Impact

- `lagrange_ops`: the gate runner gains a remote form; `start-and-hand-back-a-lane-by-command` takes the mirror as its base.
- The host profile gains `verify_host`.
- Capability: `coding-loop`.

## Consumers

- `ops/lib/gates.ex`, which every loop agent's verification passes through.
  Cost: an SSH round trip per command and the server's queue (`share-one-capacity-ledger-across-a-hosts-loops`).
  Escape hatch: a profile with no `verify_host` runs locally, as today.
- The Lagrange and product orchestrators that start lanes.
  Cost: the mirror must be up.
  Escape hatch: `--base local` for a lane the owner starts by hand, recorded in the decision log.
