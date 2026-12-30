## Why

Each coding loop keeps one driver VM alive for hours. It starts agent sessions and gates, reads the loop's database and waits. On 2026-12-30 at 18:00 five drivers on the loop host 178 held 2456, 2451, 2349, 2224 and 1744 MB, 11 GB of its 64 GB, which is the memory of several more lanes.

The memory is code. Since `coding-loop/FR-1948` a run loads its code at start, so that a rebuild of its checkout cannot mix new modules into it, and `Lagrange.Loop.LiveCode.preload/1` (`packages/lagrange_loop/lib/lagrange/loop/live_code.ex:16`) loaded the whole build of the product: 19486 modules for RESHER, of which the loop and the applications it depends on are 3867.

## What Changes

- **`coding-loop/FR-1948`**: a run loads at start the modules it can call: those of the loop's applications, and each module the configuration names with the modules it calls. The rest of the product's build stays on disk.
- The modules load in chunks of 50, so the binaries of one load do not add up to a peak the VM keeps.

## Non-Goals

- Stopping a run whose checkout moved, the second branch of the requirement.
- The memory of the gates, the test VMs and the agent sessions a driver starts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-1948`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/live_code.ex` and its caller in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`.

## Consumers

- Every product whose loop runs `mix lagrange.loop run`, `watch`, `deliver`, `plan` or `mcp`.
  Cost: a product module that no configuration names, and that a named module reaches only through a computed name (`apply/3` or a module held in data), loads at its first call, from the build as it then is.
  Escape hatch: name such a module in `.gatehouse.exs`, and the run loads it at start.

## Metric

MEASURED 2026-12-30 on a Mac with OTP 29, one VM that calls the preload on the RESHER development build and then collects its garbage. The VM without a preload holds 108 MB.

| Item | Baseline | Now | Target |
|---|---|---|---|
| Modules loaded | 19486 | 3867 | the modules a run calls |
| Resident memory | 2584 MB | 313 to 325 MB | under 600 MB |
| `:erlang.memory(:total)` | 842 MB | 173 MB | - |
| Time of the preload | 11.2 s | 2.7 s | - |
| Resident memory of a waiting driver on the loop host | 1744 to 2456 MB | not measured yet | under 600 MB |
