## Why

Finding F6 of `~/lanes/gatecost-1126.md` (lane gatecost-1126, 2026-11-26): on every lane over the wave, `loop.rehearsal` (119 changes) is a cheap red that skips 28 precommit steps, and `step:affected` stops at the first failed lane so later lanes never start. `GATEHOUSE_KEEP_GOING` cannot be passed through `lagrange-lane-gate`; the report recommends a `keep-going` option on the entry for lane runs (platform ask A7 of lane asks-1127).

The setting exists: `openspec/changes/declare-gatehouse-settings-in-one-schema/specs/gates/spec.md:48` has `GATEHOUSE_KEEP_GOING` overriding `gates.keep_going`, and `:129` prints it in a run header. The ssh entry on the check host takes a gate name and a bundle on stdin and forwards no setting.

## What Changes

- **The lane gate entry accepts `--keep-going` (`gates/FR-1579`).** The entry sets `gates.keep_going` for that run only, and the run header prints `gates.keep_going=true (lane gate option)`. Without the flag the run is as today.
- **The verdict says what it kept going past.** A kept-going run lists every failed step and every step it ran after the first failure.

## Non-Goals

- What keep-going does in the planner: `gates.keep_going` as declared.
- Detached runs: the owner's rules forbid `--detach` for lanes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-1579` (added); it extends the settings row of `declare-gatehouse-settings-in-one-schema`.

## Metric

- Lane gate runs on the wave that hid 28 steps behind `loop.rehearsal`: every lane over the wave in gatecost-1126. Target 0 hidden after the flag is used.

## Impact

- The `lagrange-lane-gate` entry script of the check host role (`packages/lagrange_host`) and `Gatehouse` run header.
