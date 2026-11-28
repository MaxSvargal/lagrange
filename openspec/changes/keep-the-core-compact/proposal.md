## Why

Lagrange is meant to be a compact core of mechanisms, with product
concerns at the ends. An audit at `main` 4ed134ad5 against eleven
architecture rules finds that the core still carries one product's
words, routes and policies, that extension points have no versions and
few contract suites, and that the gates that should hold the line miss
most of it.

Three facts carry the case:

- The product-name gate checks one word. `ops/lib/gates/source_rules/old_names.ex:18`
  matches `~r/axonn/i` only, and `ops/baselines/old_names.tsv` keeps 163
  rows, 119 of them in `packages/`. The word `studio` appears in 84
  `lib` files of `lagrange_*` packages and no gate reads it. CLAUDE.md:28
  cites `package_surface` for "a package names no product", but
  `packages/gatehouse/lib/gatehouse/package_surface.ex:2-13` has no
  name check.
- Every extension shares one supervision tree.
  `packages/lagrange_kernel/lib/lagrange/platform.ex:100,112` flattens
  `Boot.gathered(:children, oban)` into the tree that holds the repo,
  PubSub, Oban and the drain, under `:one_for_one` (line 37).
- The extension surface has no versions. `Lagrange.Extension`
  (`packages/lagrange_resource/lib/lagrange/extension.ex`) has 19
  optional callbacks and no `version/0`. Of 54 extension-tier behaviours
  with 355 callbacks, three declare a version: `Flow.Step`, `Harness` and
  `Tool`. Deprecation windows exist for functions only.

## What Changes

- The eleven rules of Axonn's `run-simple-projects-on-the-platform` D21
  and D7 become Lagrange conventions, each with its enforcement (design
  D2).
- An inventory records each package's role, its extension points and
  its violations per rule with file and line (design D1).
- Rule 9 gets gates: a product-name check over a configured word list,
  a blocking per-package budget, a supervision check per extension, a
  contract-suite presence check, a version check per extension point,
  and a ceiling on `reaches` exceptions (design D3). The CLAUDE.md
  citation is corrected to name the check that holds it.
- The fixes become follow-up changes, one per split (tasks section 4).
  This change writes no code.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: the product-name check, the package budget, the extension
  checks and the `reaches` ceiling, written as requirements by the
  follow-up gate changes.
- `platform`: per-extension supervision and versioned extension points,
  written by their follow-up changes.

## Impact

- Docs: `docs/agents/conventions.md` gains the rules; CLAUDE.md:28 names
  the right check.
- Gates: `ops/lib/gates.ex`, `ops/lib/gates/source_rules/`,
  `packages/gatehouse/lib/gatehouse/complexity.ex`, `ops/layers.exs`.
- Packages, through the follow-ups: kernel, hosting, web_kit, admin_kit,
  engine, model_access, gen, app, payments, billing.
- Products: Axonn receives the moved parts. Reelsberry names
  `lagrange_gen` (line 38 of Reelsberry's apps/reelsberry mix file) and is affected when the
  generator moves.

## Non-Goals

- No code, test or gate is changed by this change.
- No plain rename of the secret-derivation salt
  `"axonn secret_key_base "` (`packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:298`):
  it derives live secrets and needs a migration.
- No new package is created here; the splits decide that.
- No edit in Axonn, Reelsberry or RESHER.
- The window rows owned by `take-the-product-name-out-of-the-packages`
  are not re-decided here.

## Assumptions

- The rules are read from Axonn's
  `openspec/changes/run-simple-projects-on-the-platform/design.md`, D21
  and D7, at the operator's worktree on 2026-11-23.
- Product consumers are Axonn, Reelsberry (5e370d5) and RESHER
  (0944d52a), as listed in `./.gatehouse.exs:468`.
- Counts are measured at 4ed134ad5 with `git grep` and awk; they are not
  `MEASURED` rows until a follow-up records them in
  `docs/agents/measurements.md`.

## Consumers

- Axonn: receives the generator, the tenant app runtime, the studio
  words and the product parts of hosting and the admin kit.
- Reelsberry: keeps `mix lagrange.upgrade` wherever it lands.
- RESHER: uses kernel, resource, test_kit and loop; unaffected except
  by the kernel's studio naming.
