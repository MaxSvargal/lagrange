## Why

The full check of RESHER main at f9388b587 (11168 source files) ended `lost`: Credo took the gate VM to 4201 MB, past
its ceiling of 3584 MB, the watchdog of `verification/FR-1179` halted the VM with status 137
(`packages/gatehouse/lib/gatehouse/ceiling.ex:18`), and no step after Credo
ran. `lagrange-prepush` ran the gate once more at the same size, which halted at 6766 MB. Nobody learned which step
was red, and the same tree would end the same way every time.

## Evidence

- Credo starts its checks on as many workers as the VM has schedulers, and each check reads files on as many again.
  Neither its config file nor its command line bounds this (Credo 1.7.19).
- Credo alone in a VM over RESHER f9388b587, on the development host, `:erlang.memory` sampled every 200 ms:

  | schedulers | seconds | peak MB | process heaps MB | ets MB | issues |
  |---|---|---|---|---|---|
  | 32 | 243 | 4194 | 3002 | 977 | 260 |
  | 16 | 170 | 1961 | 818 | 987 | 260 |
  | 8 | 191 | 1372 | 213 | 1017 | 260 |
  | 4 | 339 | 1270 | 114 | 1017 | 260 |

## What Changes

- **`verification/FR-10635`: a step over the ceiling is red, and the gate goes on.** The watchdog kills the running step
  that holds the most memory in place of halting the VM. The halt stays for a VM with no step to kill.
- **`verification/FR-10636`: Credo of a whole tree runs on at most 8 schedulers.** It runs in a child VM with the
  scheduler flags of `testing/FR-1284`, under its own watchdog at the same ceiling.

## Non-Goals

- Raising a ceiling or dropping a step.
- Credo of a diff's files, which stays in the gate's VM.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-10635` and `verification/FR-10636`.

## Metric

- Full checks of a main that end without a verdict because of a step's memory: 0.

## Impact

- `packages/gatehouse/lib/gatehouse/`: `ceiling.ex`, `capped.ex`, `gates.ex`, `steps.ex`. No setting, resource or new module.
