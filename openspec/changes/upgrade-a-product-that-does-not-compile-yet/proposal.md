## Why

`mix lagrange.upgrade` (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:760`) cannot move a product across a rename that breaks its compile, which is the case its upgraders exist for (MEASURED on Reelsberry, 2026-11-19, de1debdb → 5b8ad9c).

## Evidence

- 2026-11-19: in Reelsberry, `mix lagrange.upgrade 5b8ad9c` ran `lagrange_billing.upgrade`, `lagrange_kernel.upgrade`, `lagrange_storage.upgrade` and `lagrange_web_kit.upgrade`, and each failed with `module LagrangeWeb.Shell.Router is not loaded` from Reelsberry's web router. The rename that would fix that line is `@web_kit_names` in `packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.upgrade.ex`.
- `Igniter.Mix.Task` runs `Mix.Task.run("compile")` before any task but `igniter.upgrade`; in an umbrella the children compile as dependencies first, so `mix do compile --no-compile + <upgrader>` compiles them too.
- The upgrade went through after the three `@web_kit_names` renames were applied by hand and the task was run again with `--from de1debdb`.
- The same run's precommit reran `encapsulated libraries` on a remote seat as `gatehouse.step encapsulated`, which has no such step: a step name with a space is split.

## What Changes

- Before the upgraders, `mix lagrange.upgrade` applies every module rename the new ref's upgraders declare as plain text over the product's sources, so the product compiles at the new ref; the upgraders then run as now.
- A precommit rerun on a remote seat passes a step name with a space as one argument.

## Non-Goals

- Upgrading a product whose code needs more than renames to compile; the upgrade still stops and names the place.

## Impact

`packages/lagrange_gen` (`mix lagrange.upgrade`), `packages/lagrange_kernel` (rename table), `packages/gatehouse` (remote rerun argv).

## Consumers

- Reelsberry, moving its pin across the web kit renames: one `mix lagrange.upgrade` (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`) run, with no hand edit before it.
  Cost: a rename's text replacement also touches comments and strings that name the old module.
  Escape hatch: `--from <ref>` reruns the upgraders after a hand edit, as now.
- Axonn, on its next pin move across a rename `packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.upgrade.ex` declares: the same one run.
  Cost: none beyond Reelsberry's.
  Escape hatch: the same.
