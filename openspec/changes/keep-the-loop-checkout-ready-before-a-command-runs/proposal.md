## Why

A loop checkout's build and deps fall behind its own `mix.lock`, and every command started there pays for it: deliveries for the Lagrange root wait one at a time on the checkout's build lock, and a product checkout whose `deps/lagrange` differs from its `mix.lock` pin runs the CLI only with `--no-deps-check` (MEASURED 2026-11-22 on dev1, 16 cores). The converge fetches deps only when it runs (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:212`), while the checkout moves with `main` between converges.

## Evidence

- 2026-11-22, dev1: answer deliveries (`mix lagrange.loop deliver RUN`, `coding-loop/FR-462`) for the `~/loops/lagrange` root all waited on one build lock under `~/loops/lagrange/_build/dev`, so they ran one at a time while other deliveries' runs waited.
- `end-and-repair-parked-runs` (`coding-loop/FR-509`, approved, task 3.2 landed 2026-11-21) says no loop command holds the build lock while its own command runs and none compiles the project. The deliveries still serialize, so either dev1's loop runs a revision without that task, or a delivery's resumed turn and gate take the same lock; this change starts by telling which.
- 2026-11-22, dev1: a product checkout's `mix.lock` pinned `lagrange` at `6c7f0bad2` while its `deps/lagrange` held `93997f804`. Every `mix lagrange.loop` call failed the deps check until run with `--no-deps-check`. The converge's setup step runs `mix deps.get` only when the lock's hash differs from the stamp the last converge wrote; a pull of `main` that moves the lock between converges is not seen.

## What Changes

- **Deps follow the lock before any loop command.** Before the watch, a delivery, a run or a one-off `mix lagrange.loop` command uses a checkout, the loop compares the checkout's `mix.lock` with the lock its `deps/` were fetched for (the converge's stamp of `repo.yml`), and on a difference runs `mix deps.get` and the deps compile once under the checkout's build lock, then goes on. The watch does it after each pull of `main`. A failed fetch is named in the command's output and the loop's log, and the command runs with the deps it has.
- **The checkout is built once per move, not once per command.** The watch compiles the checkout after a pull that changed it, before it starts deliveries, so each delivery finds a current build and takes no build lock (`coding-loop/FR-509`).
- **Deliveries run side by side.** The watch's deliveries of one checkout run in parallel up to the host profile's delivery count; a delivery that does need the build lock prints its holder as `coding-loop/FR-509/S3` says.

## Non-Goals

- Moving a product's Lagrange pin; the steward does that.
- Changing what a converge's setup step runs.

## Capabilities

### Modified Capabilities

- `loop-watch`: the watch prepares the checkout after a pull and before deliveries.
- `loop-resources`: a loop command fetches deps when the lock moved.

## Open questions for the person

- Should a deps fetch that fails stop the loop's commands in that checkout, or let them run on the old deps as today's `--no-deps-check` does? Assumed: run on, and name the failure.

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Watch` pull, `Lagrange.Loop.Delivery` start, the `mix lagrange.loop` entry), `packages/lagrange_host` (the setup stamp of `loop_host/tasks/repo.yml`, read by the loop).

## Consumers

- The Lagrange loop on dev1, whose deliveries ran one at a time on 2026-11-22: they run side by side (`packages/lagrange_loop/lib/lagrange/loop/delivery.ex`).
  Cost: one compile per pull that changes the checkout.
  Escape hatch: the delivery count in the host profile, set to 1.
- The product loop on dev1 whose CLI ran only with `--no-deps-check` after a pin move: it runs plain (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml`).
  Cost: one `mix deps.get` per lock move.
  Escape hatch: `--no-deps-check`, as now.
