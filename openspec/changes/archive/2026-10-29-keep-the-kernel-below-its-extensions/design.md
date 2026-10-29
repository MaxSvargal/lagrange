## Context

The motivation is in proposal.md, under Why. Today these modules name
engine, model access, storage, billing and observability:

- `Lagrange.Platform.Application`:
  - `children/3` starts the storage guard first, verifies the engine's flow
    queues, starts the observability supervisor, resumes interrupted engine
    steps and hands the drain the engine's running stages.
  - `boot!/0` sets up the engine's tracing.
  - `default_extensions/0` lists the billing, model access and storage
    extension modules.
- `Lagrange.Platform.Config.jobs/0` lists the same three modules.

The extension contract (`platform/FR-072`) already gives every package a
way in: `children/1`, `queues/0`, `boot_checks/0` and the rest. What it
does not cover is a step at boot and the stages a drain waits for.

The kernel's keys sit under `:lagrange_platform`, since the split
(`split-the-platform-package`) moved only billing and storage. The kernel
counts 18 unique DSL option names against a ceiling of 16.

## Goals / Non-Goals

Goals:
- The kernel names none of those packages, and FR-067 passes with no
  allowlist row.
- `:lagrange_kernel` is the only app a starter product configures for the
  kernel.
- The kernel's options count is at or under 16.

Non-Goals: the proposal's list. In addition, the order of the extensions
inside the kernel prefix is not a contract a product can set.

## Decisions

1. **Packages announce their extensions in their application env.** Each
   package's `mix.exs` lists `lagrange_extensions: [always: [...],
   default: [...]]`. `Lagrange.Platform.Config.installed_extensions/1`
   walks the loaded applications, sorted by name.
   - The alternatives were a hard-coded list of atoms (`Module.concat` or
     plain atoms) and a compile-time registry. The atom list still couples
     the kernel to the package names; FR-067 resolves atoms too. A registry
     needs a protocol consolidation step that `mix test` in one package
     does not run.
   - The default order changes from model access, storage, billing to
     billing, model access, storage. No caller depends on the order: queue
     conflicts and capability checks are set-based. The installer writes
     the section in the same sorted order.
2. **Two optional callbacks.** `boot/0` runs once the checks pass; the
   engine sets up tracing in it. `running/0` returns stages that the drain
   waits for; the engine returns `StageRunner.running/0`. An extension's
   `children/1` also gets `oban:`. With that, `Lagrange.Engine.Kernel`
   verifies its queues and starts the resume task itself.
   - The alternative was one `lifecycle/1` callback with phases. It is a
     wider surface for the same two hooks.
3. **The kernel-run layers come first.** The contributors are the
   installed packages' `always:` extensions, then `Lagrange.Platform.Kernel`,
   then the registered ones. Observability therefore starts before the
   platform supervisor, as it did. The engine now starts before
   `Lagrange.Platform.Supervisor`; neither one calls the other at start.
4. **The guard is a boot check.** Storage's `boot_checks/0` runs
   `Repository.Guard.verify_at_boot!/0`. A failure stops the boot before
   any child starts, the same as a raising child at position 0 did, but now
   it is listed with the other failures. A product that still lists the
   guard as its own child gets `:ignore` from it.
5. **An extension's checks carry its name.** The check name is
   `"#{inspect(extension)}.#{name}"`, so the engine's `stop_grace` cannot
   collide with a product's or another extension's check of the same name.
6. **The key move reads the old app for one pin.**
   - `Lagrange.Config.fetch_env/2`, for `:lagrange_kernel`, merges the key's
     value under `:lagrange_platform` beneath its own. This is the same
     merge `moved_env/3` already does for billing and storage, so every
     reader is covered without touching it.
   - `adopt_platform_keys/0`, at boot, copies those keys into the kernel's
     env for libraries that read it raw: AshAuthentication and Swoosh.
   - The `moved_keys` boot check warns once, naming each key.
   - Every one of these is `@doc deprecated: ... Removed after 2026-12-31`.
7. **Passkey options.** The strategy derives `user_verification` from
   `relying_party` and fixes `sign_in_action_name` to
   `:"sign_in_with_#{name}"`. Every caller already used exactly those
   values. The product DSL's `extensions` `options:` stays, because the
   hosting extension reads its port from it.

## Reuse record

- `Lagrange.Extension` (resource): adopted. The two new callbacks extend
  it, and `Extension.get/3` supplies the empty default.
- `Lagrange.Config.moved_env/3` and `moved_key_checks/2`: adopted as the
  pattern. The kernel's fallback is the same merge, put in `fetch_env/2`
  because the kernel and its libraries read their keys in about 150 places. The kernel's warning is a
  single check rather than one per key, since there are 30 keys.
- The OTP application env (`Application.loaded_applications/0`):
  adopted for discovery. No new registry.
- Igniter's upgrade steps (`Lagrange.Product.Upgrade`,
  `mix lagrange_kernel.upgrade`): not adopted. The fallback already covers
  the pin, and a config rewrite across `config/*.exs` would also have to
  rewrite product code passing `otp_app: :lagrange_platform`.
- `Spark.Dsl` `options` (`Lagrange.Product` extensions): kept. Hosting
  depends on it.

## Enforcement

- `ops/test/promoted/split_the_framework_into_its_own_repo/package_names_its_dependencies_test.exs`
  (FR-067) fails on any kernel reference to a package above it.
- `Gatehouse.PackageSurface` holds `options.ceiling` in precommit at 16.
- The deprecations gate fails each `Removed after 2026-12-31` entry once
  that date passes.
- The scenario tests named in tasks.md.

## Risks / Trade-offs

- [A product passes `shell_pipelines otp_app: :lagrange_platform`, or
  reads `Application.get_env(:lagrange_platform, ...)` itself] → the boot
  copies the old keys into `:lagrange_kernel`, but not the other way. The
  CHANGELOG names the `otp_app` change, and axonn and Reelsberry move at
  their pin.
- [An application env that lists a module which does not exist] →
  `Extension.get/3` returns the empty default, so the package contributes
  nothing. The FR-072 S11 test pins the shape.
- [A sorted default order changes where extension children start] → the
  children of the three default extensions do not depend on one another.
  The S6 test asserts the order.

## Migration Plan

A product moves `config :lagrange_platform` to `config :lagrange_kernel`
before 2026-12-31, renames `--skip stop_grace` to
`--skip Lagrange.Engine.Kernel.stop_grace`, and drops `user_verification`
and `sign_in_action_name` from its passkey strategies. To roll back,
revert the pin. The old keys keep working throughout the window.
