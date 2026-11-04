## Context

A Lagrange product depends on `{:lagrange, git: ..., ref: ...}` and names its packages by `path:` into `deps/lagrange/packages`. Each package's `mix.exs` declares its own dependencies, some by `git:`, `github:` or `path:` with `override: true`. When the product declares the same dependency, Mix must converge two specs. A root package's override and an app-level product override that differ end in "Dependencies have diverged". This was reproduced in a scratch umbrella before the change.

## Reuse record

- `Gatehouse.Connection` and `Gatehouse.Graph.Surface.packages/1` already mark a Lagrange package by its `api.snapshot`. The check takes that marker, so the gate sees the same packages they do.
- `Gatehouse.Check` and `Gatehouse.Finding` carry the step. A blocking finding fails it and the rest report, which is the two tiers this change needs. No new step kind.
- `Gatehouse.DepsAudit` audits the lock for advisories. It does not read who declares a dependency, so it is not the home.
- `Mix.Project.in_project/4` was rejected for reading a package's or a fixture's `mix.exs`. It caches by app: the same app from a second path returned the first path's config, measured. The new ref's packages and the test fixtures need a fresh read each time, so the check parses each file with `Code.string_to_quoted/1` and walks the `deps` bodies.
- `Lagrange.Product.Upgrade.gate_host_playbook/1` already adds a step to a product's `precommit`. Its list edit is now shared with `gate_restated_deps/1`.

## Decisions

**Every restatement is found, and only a pin blocks.** A restatement is pinned when either side names it by `git:`, `github:`, `path:` or `override: true`. That is the shape that diverges. A restated hex range converges and only drifts, so it is reported. `@hex_blocks` in `LagrangeGen.RestatedDeps` turns it into a failure. It is an attribute, not config, because the package's ceilings allow no config key and no environment variable.

**What a package declares that does not reach the product is the product's.** A package's `only:` dependency outside `:prod` and its `optional: true` one are not resolved for the product, so the product must name them to have them. A sibling `path:` into the framework's `packages/` is a Lagrange package, which the product names by design. That leaves out `gatehouse` and `live_optimistic`, which appeared pinned in the overlap table.

**The message names the fix.** It names the dependency, each package that declares it, and says to delete the line, and to add the app to `extra_applications` if the product calls it. A removed line otherwise drops the app from the product's release when the product calls it directly.

**The upgrade checks the new ref before it pins.** The packages at the new ref are read with `git show`, the same way the task already finds their upgraders. A restated pin fails the bump before any file is written. A hex range is a `reported` step, and the bump goes on.

**The gate reaches existing products through the kernel's upgrade.** Products configure their own `.gatehouse.exs`, so a new default reaches only new apps. The kernel's upgrade adds the step to `precommit` the way it adds the host playbook check. It is keyed to the commit that adds the check, so a product takes it on its first bump past it.

**A product may name `live_optimistic`.** It is a Lagrange package, so the check leaves it to the product, as it does `lagrange_*`. `mix usage_rules.sync` reads only the dependencies the product's `mix.exs` files declare, by name or by regex (`discover_deps/1` in `usage_rules` 1.3), so naming the package is how a product gets its skill. A pattern like `~r/^lagrange_/` matches only declared names too.

**`mix gatehouse.fix` takes the gate's environment.** A Mix alias's preferred env sets `Mix.env` and not the OS `MIX_ENV`, and `mix gatehouse.fix` run by name took `dev`. The task now reruns itself in the env `cli/0` prefers for `precommit`, and each fix's shell gets the VM's `MIX_ENV`. `@preferred_cli_env` on the task was tried first: Mix 1.20 deprecates it and ignores it.

**Enforcement.** The `restated deps` gate step in a product's `precommit`, and the pre-pin step of `mix lagrange.upgrade`.
