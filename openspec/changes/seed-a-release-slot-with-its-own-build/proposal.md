## Why

(Evidence: `## Evidence` below; code at `packages/lagrange_hosting/lib/lagrange/hosting/publish/candidate.ex`.)

The owner, 2026-12-06 (translated): "I agree with all the proposals, take them all into specs and implementation." The proposal was to stop filling the production host's disk with builds nothing runs.

Measured on production host 130 on 2026-12-06 (read only): the disk is 119G with 1.7G free, and one tenant workspace is about 950M, of which `.slots/a` is 348M and `.slots/b` is 413M. Each slot holds a full `_build` with `dev`, `test` and `published`, plus `_release`. The root `_build` adds 140M and `deps` 40M. One tenant holds 126 workspaces (11G).

The cause is the seed of a candidate slot. `Lagrange.Hosting.Publish.Candidate.seed_script/3` (`packages/lagrange_hosting/lib/lagrange/hosting/publish/candidate.ex:146`) fills a candidate slot with `cp -a` of the serving slot's whole `_build` and `deps`, every env, so each slot starts as a full duplicate and nothing shares a second link. What a slot needs is smaller: a publish compiles into `_build/dev` and `_build/prod` (`packages/lagrange_hosting/lib/lagrange/hosting/publish/phases.ex:191`, `packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex:274`), and the start rebuilds `_build/published` from `_build/dev` every time (`rm -rf` then `cp -a`). `_build/test` is read by nothing in a slot (`sandbox/FR-253` already forbids copying it into a production build). `_build/published` is rebuilt at each start, so a copy of it is dead weight.

## What Changes

- **A candidate slot is seeded with the envs a publish compiles into (`sandbox/FR-1586`).** `seed_script/3` copies `deps` and `_build/dev` and `_build/prod`, and never any other `_build/<env>` (`test`, `published`, a stray one). The set of envs is one module attribute read by the script and the scenarios.
- **The copy stays a courtesy.** A copy that fails still exits 0: a failed copy is a slower compile, never a failed publish. The three tiers (`:reload`, `:restart`, `:replace`) keep their meaning.
- **The copy primitive is one function.** Copy-on-write is left a place to land: the parallel draft that moves tenant workspaces to a reflink filesystem on the gateway changes only the copy flag, not the set of envs.

## Non-Goals

- Sweeping builds that already exist (`sweep-idle-slots-and-workspaces`).
- Moving workspaces to a reflink filesystem (a parallel draft); the script only keeps one place to add `--reflink=auto`.
- Changing what a slot runs from: `_build/published` is still rebuilt from `_build/dev` at each start, and a release still runs from `_release`.
- Seeding the prebuilt set (`sandbox/FR-111`); it is untouched.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-1586`.

## Impact

- `packages/lagrange_hosting`: `Lagrange.Hosting.Publish.Candidate.seed_script/3` and its tests.
- Apps: lagrange_hosting.
- Every tenant workspace on a gateway: the next publish into a slot copies less.

## Consumers

- Axonn and Reelsberry sites published through hosting: a candidate slot holds `dev` and `prod` builds beside `deps`, not `test` and `published`.
  Cost: none expected; a start that finds no `_build/published` rebuilds it from `_build/dev`, which it does today.
  Escape hatch: none; a revert restores the full copy.
- A Lagrange-hosted tenant workspace on a gateway (any product): the same seed, through the same function.
  Cost: none.
  Escape hatch: the same revert.

## Evidence

- Measured on production host 130, 2026-12-06, read only: disk 119G, 1.7G free; workspace 950M; `.slots/a` 348M, `.slots/b` 413M, each with `dev`, `test`, `published` and `_release`; root `_build` 140M; `deps` 40M; 126 workspaces of one tenant 11G.
- `seed_script(:reload, from, to)` copies `_build` and `deps` whole; `:restart` then drops only the app's own lib.
