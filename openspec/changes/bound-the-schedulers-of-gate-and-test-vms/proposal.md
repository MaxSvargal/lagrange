## Why

The loop host runs every gate and test VM with Erlang's default of one
scheduler per core. MEASURED 2026-11-14 on that host (16 cores, run
queue 94 to 136): 53 BEAM VMs held 848 scheduler threads, about 300k
context switches a second. Only the 7 child VMs of a gate had busy-wait
off (`testing/FR-908`, `Gatehouse.Budget.export_child_env/1`); the gate
VMs the loop starts (`Lagrange.Loop.Gate.check/4`) and the `mix test`
VMs a coder turn starts from its shell had neither busy-wait off nor a
scheduler bound.

On the same host, while every loop ran, the `gatehouse_openspec` suite
with `+S 2:2` and busy-wait off took 28% less CPU, 6% less wall time and
80% fewer context switches than with no flags, two runs each (record:
`docs/measurements/2026.md`, "From the VM schedulers of gates and
tests"). Sixteen idle schedulers per VM cost CPU the other seats need.

## Evidence

MEASURED 2026-12-12 on 178 (64 vCPU), the census of task 2.2 taken by
`cut-the-loop-hosts-cpu-overhead-found-on-1212`: 53 `beam.smp` VMs. 21
ran `+S 64`, 11 ran `+S 8` and 21 ran `+S 2`, and every VM whose
`ERL_AFLAGS` could be read had busy-wait off. 16 of the `+S 64` VMs were
idle loop `run` and `deliver` VMs, at 0.0% CPU and 3 to 5 context switches
a second each. The busy `+S 64` VMs were commit guards run outside a seat
and the steward. Over 20 s the `+S 2`, `+S 8` and `+S 64` VMs made
92,248, 52,986 and 22,289 context switches a second, of 264,138 on the
host (`vmstat` mean over 21 min). Run queue 72.5, load 86.4.

## What Changes

- The gate and lane runners add `+S N:N` to the child env of
  `testing/FR-908`, N the seat's core share: online schedulers over
  `GATEHOUSE_SEATS` (1 when unset), over the units for a test lane,
  at least 2.
- The loop starts each gate check and each coder turn with
  `GATEHOUSE_SEATS` set to its limit of turns at once and with the same
  `ERL_AFLAGS`, so the gate VM and the coder's own `mix` VMs are bound too.
- `vm_schedulers:` in `.gatehouse.exs` (`:share`, the default; `:off`; or
  a pinned N) and `GATEHOUSE_VM_SCHEDULERS=off` turn the bound off. An
  operator's `+S` is kept. Releases carry neither.

## Non-Goals

- The `mix lagrange.loop run` and `watch` VMs. They sat at 0.1 to 0.2%
  CPU each when measured; a follow-up can bound them through the
  watch's `systemd-run` if a measurement shows a cost.
- Seat counts, timeouts and the lane budget of `testing/FR-901`. This
  change bounds threads per VM, not how many VMs run.
- A share of one scheduler. Only two was measured.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1284`.
- `coding-loop`: adds `coding-loop/FR-419`.

## Impact

- gatehouse: `Gatehouse.Budget.child_env/2` gains the share and the
  setting; `vm_schedulers` joins the known `.gatehouse.exs` keys.
- lagrange_loop: `Lagrange.Loop.Gate.check/4` and the agent CLI's turn
  env carry `GATEHOUSE_SEATS` and `ERL_AFLAGS`.

## Consumers

- RESHER: its `.gatehouse.exs` gates, run by its loops on the shared
  loop host, start gate and test VMs on two schedulers each, so they
  take less of the host's CPU.
  Cost: none in code.
  Escape hatch: `vm_schedulers: :off` in its `.gatehouse.exs`.
- Axonn, Reelsberry: their gates bind child VMs through their pin. On a
  laptop with no `GATEHOUSE_SEATS` a gate's child VM gets the whole
  machine over its lanes, so a gate run by hand changes little.
  Cost: none in code.
  Escape hatch: as for RESHER.
