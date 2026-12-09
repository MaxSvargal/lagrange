## Why

`lagrange-mix` caps the runs it starts on the loop host with `LAGRANGE_MIX_LOCAL_SLOTS` fallback slots, each an flock held on fd 8 through the `exec` for the life of the run (`take_slot`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:149`). The loop's own VM, `mix lagrange.loop watch`, asks a seat to compile its build; when every seat is busy the same `remote` loop admits it here (`lagrange-mix:442`, `admit_here || run_here`), so a watch VM that runs for days holds a slot for days. On 217 the watches and two long landings held every slot, and any other run that needed one, even a read-only command outside a git work tree, could not start (`## Evidence`). A slot has no age, so nothing ever gives it back while its holder lives.

## Evidence

- 2026-12-08, loop host 217.194.148.240 (16 cores, so 4 slots under `/run/lagrange-mix`): the four slot files were held by `mix lagrange.loop watch` VMs started 31 to 34 hours earlier, and `mix gatehouse.land` and a hand-back queued behind them; `mix metrics` run outside a git work tree failed with `not in a git work tree; all 4 fallback slots taken, the run waits for room` until it gave up.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:265` on c0e1f7a194: a run outside a git work tree goes to `fallback`, which needs room and a slot.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:249` on c0e1f7a194: only `help`, `local.hex`, `local.rebar`, `archive*`, `-v` and `-h` skip routing.

## What Changes

- **`coding-loop/FR-2170`: the loop's VM and read-only commands take no fallback slot.** `mix lagrange.loop ...` runs as `local-vm` and never takes a slot: when its seat compile is refused for busy seats it runs on the newest cached build of its repository, as an agent hook's task does (`deployment/FR-1676/S7`), and waits for a seat only when there is none. `mix help`, and `mix lagrange.loop status|inbox|metrics|results|roadmap|log`, need neither a slot nor a seat, in or outside a git work tree.
- **`coding-loop/FR-2171`: a fallback slot is a lease with a maximum age.** A slot holder writes its pid, start time and command into the slot file. A slot held longer than `LAGRANGE_MIX_SLOT_MAX_S` (role setting, default 7200) no longer counts toward the cap: the next run that needs a slot takes it over through a new generation of the slot file, says once on stderr which pid, command and age it reclaimed, and appends the line to `build-fallback.log`. A live holder is never signalled.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2170` and `coding-loop/FR-2171` (added), narrowing the slot rule of `coding-loop/FR-1919`.

## Non-Goals

- Changing the slot count, the CPU ceiling or the disk floor (`admit-a-fallback-run-under-a-cpu-ceiling`).
- Killing or renicing a holder past its lease: the owner's rule is log, not kill.
- Moving the routing into Elixir: `decide-the-loop-host-mix-route-in-elixir`, which depends on this change.

## Metric

- Slot-hours held by `lagrange.loop` VMs on a loop host: on 217, 4 slots for over 30 hours on 2026-12-08; target 0.

## Impact

- `packages/lagrange_host`: `lagrange-mix` (task classes, `take_slot`, the VM's busy path), the role default and `mix.env` template for `LAGRANGE_MIX_SLOT_MAX_S`, `test/loop_host_mix_test.exs`.
