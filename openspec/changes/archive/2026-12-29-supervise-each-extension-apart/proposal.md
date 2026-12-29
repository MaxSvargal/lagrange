## Why

Every extension's children sit in one flat tree with the default intensity,
three restarts in five seconds (`packages/lagrange_kernel/lib/lagrange/platform.ex:39`,
`packages/lagrange_kernel/lib/lagrange/platform.ex:100`).
A crash loop in one extension ends `Lagrange.Platform`, and with it the
repo, PubSub and Oban of every other (`audit-the-architecture` S2, finding 4).
No process of the platform has a heap bound, so one growing process can
take the node's memory (`audit-the-architecture` S2).
`keep-the-core-compact` decision 1.8 gives each extension a supervisor, and
the audit's task 3.1 adds its own intensity, no escalation and a heap bound.

## What Changes

- Each extension's children run under a supervisor named for the extension,
  with its own intensity.
- An extension whose supervisor gives up is started again after a delay
  that grows to a minute. The platform and the other extensions go on.
- Processes the platform starts run under a heap bound of 2 GiB, or the
  product's `max_heap_mb:`. A process over it is ended and logged.

## Decisions

- 2026-11-24, operator's brief: "draft, then implement" (Phase 1, item 4).
  The orchestrator applies that approval; it is not its own.
- 2026-11-24, orchestrator: `max_heap_size` is not inherited by a process a
  supervisor starts, and no library sets it on another process, so a bound on
  an extension's processes alone cannot be imposed from outside. The bound
  is the VM's default, set before the platform starts anything, which is how
  a bound reaches every extension. Two gigabytes is past any heap a working
  process of these hosts holds; shared binaries do not count against it.
- 2026-11-24, orchestrator: an extension that does not start at boot stops
  the boot, as today.

## Impact

- `packages/lagrange_kernel/lib/lagrange/platform.ex`,
  `platform_application.ex`; the tree a test reads.
- `packages/lagrange_engine/test/lagrange/engine/platform_entry_test.exs`,
  `packages/lagrange_hosting/test/lagrange/hosting/extension_test.exs`, and
  `packages/lagrange_model_access/test/` tests that read the tree.

## Non-Goals

- `version/0` and the callback ceilings of decision 1.8.
- Isolating the repo, PubSub or Oban, and separate Oban instances.
- A tenant's own heap bound.

## Assumptions

- An extension's supervisor starts its children in the order the extension
  lists them, as the tree does today.
- A product's `max_heap_mb: 0` turns the bound off.

## Consumers

- `apps/lagrange_console/lib/lagrange_console/application.ex` starts the platform.
  Cost: one supervisor and one process per extension; a process over 2 GiB
  of heap is ended.
  Escape hatch: `config :lagrange_kernel, Lagrange.Platform, max_heap_mb: 0`.
- Axonn, Reelsberry and RESHER, through the same child.
  Cost: an extension child is found under its supervisor, not in
  `Supervisor.which_children(Lagrange.Platform)`.
  Escape hatch: none needed; a lookup by name is unchanged.
