## Context

The lane gate is `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`; the step scheduler is `Gatehouse.Gates`; the watch's limit is `Lagrange.Loop.Limits`; the park answer is `Lagrange.Loop.BaseChanged`.

## Decisions

### D1. The swap bound counts only with memory under twice the floor

On 178 on 2026-12-13 the swap was 8191 of 8191 MB with 26.9 GB available. Swapped pages of idle processes do not come back by themselves, so "swap over 50%" alone would refuse every lane run until a person cycles swap. Swap counts while `MemAvailable` is under twice the floor, where a new run would push more out. Options were: the owner's rule as written (blocks the host), swap-in rate from `/proc/vmstat` (needs two readings and a store), this one (one reading). Landings and the main prove are not refused, so a train keeps moving.

### D2. First red by its own switch

Fixture suites run with `GATEHOUSE_KEEP_GOING=0` (`Gatehouse.Tests.Lanes`), and their precommits report every red. Keying the precommit's stop on that alone would change them; `GATEHOUSE_PRECOMMIT_FIRST_RED=1` comes only from the lane gate.

### D3. Silence 900 s

A step that collects a subprocess's output prints nothing until it ends; under load a compile can be quiet for minutes. 900 s stops the hung run (the measured red runs end at 650 to 870 s of a 3600 s wall) without reddening a slow step.

### D4. A stopped unit's peak is its highest sample

`testing/FR-1586/S2` wants figures for a run stopped at its wall; a stopped unit's own end never runs, so the peak falls back to the sampler's highest `memory.current`, and the CPU is `-`.

### D5. The removed file comes from the ask

The thrice finding's ask is `inspect({file, message})`; `BaseChanged` reads `{"FILE", ` from the ask, so no new store is needed.
