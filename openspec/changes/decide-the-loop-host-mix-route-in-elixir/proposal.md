## Why

The mix of a loop host, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`, is 539 lines of bash on c0e1f7a194, 56 of them a header comment that restates its spec. It decides, in shell, which commands run here at once, which go to a seat, the order of check hosts, the CPU ceiling from two `/proc/stat` readings, the disk floor, the slots, the warm checkout and the fallback order (`take_slot` at `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:149`), and it also moves the work tree as a bundle and applies the result. Each fault of the last weeks was a routing decision made in shell (`## Evidence`), and each fix added a branch tested only through stand-in commands in `packages/lagrange_host/test/loop_host_mix_test.exs`. The decision is pure data in, a placement out; it belongs in a tested Elixir module.

## Evidence

- `keep-loop-vms-out-of-the-fallback-slots` (2026-12-08, 217): the VM's compile fell into the fallback branch and held a slot for 31 to 34 hours; the branch order lives in the `remote` loop at `lagrange-mix:400-450`.
- `admit-a-fallback-run-under-a-cpu-ceiling` (2026-12-05, 130): the load test admitted no fallback for days; the lanes switched it off with a fake load file.
- `send-a-mix-run-in-its-callers-seat-class` (2026-12-05, 178): every run went as class lane because the shim passed no class.
- `packages/lagrange_host/test/loop_host_mix_test.exs` and `loop_host_mix_local_test.exs` drive the shim through stand-in `ssh`, `nproc` and `/proc/stat` files; a routing case needs a full bundle round trip.

## What Changes

- **`deployment/FR-2236`: the placement of a loop host's mix run is decided by `LagrangeHost.MixRoute`.** A pure function takes the facts the shim gathers (the task and its arguments, the env settings, whether the directory is a git work tree, the check hosts' answers, two CPU readings, free disk, the slot records, cached builds) and returns one placement: `here_now`, `cached_vm`, `seat HOST CLASS`, `fallback_seat HOST`, `warm`, `here_fallback SLOT`, `wait REASON` or `refuse REASON`, with the line to say. An escript, `lagrange-mix-route`, built from `packages/lagrange_host` and installed by the loop_host role beside the shim, reads the facts as JSON on stdin and prints the placement. `lagrange-mix` keeps gathering facts, the bundle transport and applying the result, and executes the placement; its routing branches and the spec in its header go.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2236` (added), restating where the rules of `coding-loop/FR-1919`, `coding-loop/FR-2170`, `coding-loop/FR-2171`, `deployment/FR-1676` and `deployment/FR-2040` are decided; their behaviour is unchanged.

## Non-Goals

- Changing any routing rule: every existing scenario of the shim is the oracle, unchanged.
- Moving the bundle transport, the seat side (`lagrange-mix-seat`, `lagrange-lane-gate`) or the health collector into Elixir.
- A long-running routing daemon.

## Metric

- Lines of routing logic in `lagrange-mix`: about 300 today; target under 80 (fact gathering and exec only), counted by `wc -l` less the transport functions.

## Impact

- `packages/lagrange_host`: new `LagrangeHost.MixRoute` and its escript, `lagrange-mix` reduced, the loop_host role's install task for the escript, new `test/mix_route_test.exs`; the shim tests stay.
