## Why

`consume-the-framework-without-its-checkout` made `lagrange_kernel.upgrade`
inline the package config files a product imported, whole, per environment.
On a Reelsberry 33f0c2b rehearsal `config/config.exs` grew from 89 lines to
453, with 24 references to the kernel suite's own wiring: its test repo's
connection, its fixtures and its `AXONN_*` reads. The product would carry
the packages' suite wiring forever, the coupling the change set out to
remove.

## What Changes

- Every key the package config files set is one of three kinds:
  - the package's own suite wiring (its test repo's connection, fixtures,
    `AXONN_*` reads, suite tuning): stays in the package;
  - a default any product needs: moves into the package;
  - product-owned (domains, the tenant's resources, the repo, ports,
    identity settings and the like): the upgrade writes it.
- Defaults move into the packages:
  - the engine's consumption resource defaults to
    `Lagrange.Engine.HostConsumption`;
  - the engine's queues fall back to `Lagrange.Engine.Kernel.queues/0` when
    no Oban instance runs;
  - the engine test kit's glue defaults to `Lagrange.Engine.Test.PlatformGlue`;
  - `Lagrange.Platform.TestRepo` takes its connection from `AXONN_TEST_DB_*`
    in its own `init/2`;
  - `LagrangeTestKit.start/1`'s `objects:` fills the local test object
    store's connection (`LagrangeTestKit.Bucket.connection/2`).
- The upgrade drops the imports and writes, of a fixed list of product-owned
  keys, those the imports gave and the product does not set, with the values
  the imports gave. A key every environment had goes where the imports were;
  one only some environments had goes into that environment's file.
- The starter stops writing the engine's consumption resource.

## Non-Goals

- Changing the values a product had: each written key keeps its value.
- Moving Reelsberry's tests off the kernel's test repo or the engine's test
  pipelines: its own tests name them, so its `config/test.exs` names them.
