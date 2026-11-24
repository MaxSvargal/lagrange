## Why

The owner, 2026-11-24, in chat (translated): "What if agents on the dev
server worked with code on the CI machine remotely? It has disk and
resources. We stop duplicating repositories and can improve our network. It
must be transparent and automated in the platform. Harness accounts can be
set up on any of our machines and an agent can work on any remote machine
too. It must balance: if servers are overloaded and answer slowly, the
development workspace can move to local."

This is the first of three drafts (this one, then
`pool-claude-accounts-and-place-runs-across-the-fleet`, then
`move-a-run-between-hosts-at-a-turn-boundary`). It moves the first unit of
work: one loop run's coder and reviewer turns, its worktree and its gates,
onto the check host 178.172.172.255, under an account and a slice of their
own. MEASURED 2026-11-24 (design.md, `## Evidence`): 130.17.17.61 sat at
load 73 on 16 cores with 4.0 GB free of 296 GB (99%), while the 32 cores of
178 swung between load 1.9 and 78.9 the same day.

What the platform already has, and what it lacks:

- **Every agent turn runs on the loop host.** The turn command is
  `sudo -n lagrange-as USER sh -c ...` in a local worktree
  (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:14`,
  `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:190`), and
  `lagrange-as` execs on the same machine
  (`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:79`).
  Only gates leave the host: `Lagrange.Loop.Gate.Route` sends a gate to a
  remote seat (`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:3-12`),
  and `lagrange-lane-gate` runs it there in `lagrange-runs.slice`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:753`).
- **The fleet knows two roles.** A fleet row is `:loop` or `:check`
  (`packages/lagrange_host/lib/lagrange_host/fleet.ex:11`), and a check host
  gets seats and mirrors only
  (`describe-the-host-fleet-in-one-file`, `deployment/FR-478` to
  `deployment/FR-481`,
  `openspec/changes/describe-the-host-fleet-in-one-file/proposal.md:26-35`).
  This change adds `agents:` to the fleet rows of `deployment/FR-478`.
  No row says that a host may hold agent work, under which account, or with
  which share of its cores.
- **The check host admits gates by its load.** A light gate needs 10 idle
  cores, a heavy one a five-minute load under 1.5 per core
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:672-684`).
  An agent turn on 178 raises the same `/proc/loadavg`, so without a bound
  of its own it closes the seats it should spare. Tests are load-sensitive:
  they pass at load 20 and fail at 40 to 60
  (`openspec/changes/admit-coders-and-agents-by-measured-load/proposal.md:23-24`).
- **A run's life is one host's.** The turn limit counts the run units of
  the owner on this host (`openspec/specs/loop-resources/spec.md:69-76`), a
  parked run keeps its changes under `refs/loop/<run>/<task>`
  (`openspec/changes/free-the-slots-parked-loops-hold/design.md:49`), and the
  reaper returns orphaned runs on this host only
  (`packages/lagrange_loop/lib/lagrange/loop/reap.ex:36`).

## What Changes

- **`deployment/FR-585`: a fleet row may hold agent work.** A fleet row
  takes `agents:` (an account name, a CPU quota in cores, a memory ceiling,
  a seat reserve and the products allowed). On such a host the `loop_host`
  role creates that Unix account outside the gate account's groups, a
  system slice `lagrange-agents.slice` with `CPUWeight=20`, the row's
  `CPUQuota` and `MemoryMax`, and leaves every gate clone, pass store and
  key unwritable and unreadable to the account.
- **`deployment/FR-586`: agents yield to gates on a shared host.** The agent
  account's turn admission on a host with `role: :check` holds a new turn
  while fewer than the row's reserved gate seats are free, while a gate
  waits in the host's queue, or while the five-minute load is at or over
  1.0 per core (below the gates' 1.5).
- **`coding-loop/FR-838`: a run may execute on a remote agent host.** The
  watch stays the product's one dispatcher on its loop host. For a run
  placed on a remote host it creates the worktree there from the host's
  fetch cache of the product's loop mirror (`deployment/FR-557`) and the
  host's warm slot, runs each turn there as a transient unit of the agent
  account in `lagrange-agents.slice` over one multiplexed SSH connection,
  reads the turn's stream on the loop host, and pushes every task commit and
  every turn-end keep ref to the loop mirror only.
- **`coding-loop/FR-839`: a lost link ends the turn, not the run.** A remote
  turn unit stops itself when its controller has been gone for 300 s, as
  `lagrange-lane-gate` does for a gate client. The runner records the turn
  as `harness_fault` with cause `link`, and the run restarts from its last
  pushed ref, guarded by `--force-with-lease`, so a stale remote cannot
  overwrite the restarted run's ref.
- **`coding-loop/FR-840`: the run says where it runs.** Each run row and
  each `gate_run` and turn event carries the executor host. `mix
  lagrange.loop status` prints it, and the per-host turn limit of
  `coding-loop/FR-321` is read from the executor host's own profile.

## Non-Goals

- A fleet-wide account pool and automatic placement: the next draft,
  `pool-claude-accounts-and-place-runs-across-the-fleet`. Here the loop
  setting `loop: [executor:]` names the one remote host a product's runs go
  to while it admits them (design D2).
- Moving a running run: `move-a-run-between-hosts-at-a-turn-boundary`.
- A network file system for worktrees (design D1, option B).
- Handling any token: a person signs the agent account in on the host with
  `claude /login` once (`CLAUDE.md`, "Credentials").
- RESHER's off-limits directories: the remote worktree is a clone of the
  loop mirror, which holds none of them (design.md, `## Evidence`).

## Open questions for the person

1. **A dev workload on the CI host.** Agents run arbitrary Bash, tests and
   network calls as their own Unix account on the machine whose verdicts
   gate every merge. Is a separate account, slice and read-only gate tree
   enough, or must agent turns on 178 run in a container or VM boundary
   (design D4, option C)?
2. **The share of 178.** The draft proposes 8 of 32 cores and 16 GB as the
   agent quota and 2 reserved gate seats. Which numbers does the owner want?
3. **Which products may run agents on 178.** Lagrange and RESHER already
   have mirrors there. Axonn is never held on dev1
   (`openspec/changes/build-only-the-products-a-host-declares-in-the-canary/design.md:22`);
   may it run on 178?
4. **Which Claude account signs in on 178**, and does its subscription allow
   concurrent use on two machines? The rate limit is per account, so a new
   host adds no model capacity, only CPU, memory and disk.
5. **Postgres for remote runs.** Tests need a database. Use the check host's
   gate Postgres with its own role and connection budget, or a second
   instance for agents?
6. **The network.** "Improve our network" is not designed here: plain SSH
   with a multiplexed master is assumed. Should the hosts get a private
   link (WireGuard, as `place-sandboxes-on-a-remote-gateway-first` chose
   for its NFS, `openspec/changes/place-sandboxes-on-a-remote-gateway-first/design.md:109-121`)?
7. **Disk of 178** was not measured (the only command run there was
   `cat /proc/loadavg`). A person reads `df -h` there before task 4.1.

## Capabilities

### Modified Capabilities

- `loop-host`: `deployment/FR-585`, `deployment/FR-586`.
- `coding-loop`: `coding-loop/FR-838`, `coding-loop/FR-839`, `coding-loop/FR-840`.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Fleet` (the `agents:` key), the
  `loop_host` role (agent account, `lagrange-agents.slice`, modes of gate
  trees), `lagrange-lane-gate` (the agent yield file it writes).
- `packages/lagrange_loop`: `Lagrange.Loop.Agent.Cli` (a remote prefix),
  `Lagrange.Loop.Worktree` (create on a host), the runner's git calls, the
  run row and events (`executor_host`).
- Hosts: 178 gets one Unix account and one slice; a person signs it in.

## Consumers

- Lagrange's own loop on 130, whose turns start in `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`: its runs can execute on 178.
  - Cost: one fleet row and one sign-in.
  - Escape hatch: with no `loop: [executor:]` every run executes locally, as today.
- RESHER's loop on 130, once its Lagrange pin includes the change (RESHER loop units run the Lagrange code they pin).
  - Cost: a pin bump.
  - Escape hatch: with no `loop: [executor:]` every run executes locally, as today.
