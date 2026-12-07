## Context

The prewarmed set is copied whole per dependency into a sandbox's
workspace (`Lagrange.Hosting.Schema`, the prewarm step, every
`_build/*/lib/*`). The build script bakes only `_build/dev` and `_build/test`.

## Decisions

D1. Bake `_build/prod` beside the other two, compiled from the same lock.
Mix trusts a dependency build whose lock entry matches, so the release
step reuses it with no change to `release_command/0`.

D2. Keep the 900 s step limit. With the dependencies prebuilt the release
compiles the app alone; raising the limit would only hide a regression.

## Risks

The image grows by the prod build of the prewarmed set. The host's image
prune (`prune-releases-and-cap-syslog-on-the-host`) bounds the disk.
