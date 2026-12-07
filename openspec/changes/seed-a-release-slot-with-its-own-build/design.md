## Context

See proposal.md, Why. The tree read is `server/main` at `7fcecedd18`.

- `Candidate.seed/4` runs `seed_script/3` inside the sandbox over `Hosting.execute_in_sandbox/3`, with a 600 s timeout. Any non-zero exit becomes `{:error, {:seed, ...}}`, which the publish treats as a slower build; the script itself always `exit 0`.
- The publish steps compile into `_build/dev` (`materialized_app.ex:275`) and the release command compiles `MIX_ENV=prod` (`phases.ex:191`). A slot started from source rebuilds `_build/published` from `_build/dev` before every launch (`materialized_app.ex:274`).

## Goals / Non-Goals

**Goals:** a candidate slot holds only builds a publish reads; the seed stays tolerant.

**Non-Goals:** see proposal.md.

## Decisions

### D1. The seeded envs are the ones a publish compiles into: `dev` and `prod`

The brief of this draft said "only the `_build/<env>` it runs, never test or dev builds". A slot started from source runs `_build/published`, but that tree is rebuilt from `_build/dev` at each start, so seeding `published` saves nothing and seeding no `dev` makes every candidate compile the whole application cold, which is the cost the `:reload` tier exists to avoid. The decision is therefore `dev` and `prod` (see the decision record below).

The set is one module attribute, `@seeded_envs ~w(dev prod)`, used to build the script. An env nobody lists is never copied, so a new env a tool leaves in `_build` cannot grow a slot again. This is fail closed on size.

### D2. The script copies named directories, never a glob of `_build`

`mkdir -p to/_build` then, per env present in `from/_build`, `cp -a from/_build/ENV to/_build/ENV`; `deps` as now. A missing env is skipped. The `:restart` tail (drop the app's own lib under each `_build/*/lib/$app`) is unchanged because the globs now run over fewer dirs. `:replace` is unchanged.

### D3. One copy primitive

The `cp -a` call is one private function in `Candidate`, so a reflink flag lands in one place. Nothing else in this change depends on the filesystem.

### Reuse record

| Candidate | Use |
|---|---|
| `Candidate.seed_script/3` and its three tiers | adopted: edited in place |
| `sandbox/FR-253` (a production build never copies `_build/test`) | adopted: the same rule, extended to every slot seed |
| a `_build` exclude list (`--exclude test`) | rejected: an allow-list fails closed |
| hard links for the copy | rejected: a slot writes into its build; shared inodes would corrupt the serving slot |

### Enforcement

`sandbox/FR-1586` is graded by running the real `seed_script/3` with `sh` over a temp tree holding `_build/{dev,prod,test,published}` and `deps`, and reading what the target holds.

## Risks / Trade-offs

- [A product whose publish compiles into an env we do not list] → its first publish into a slot compiles that env cold; slower, never failed. Adding the env is one word.
- [`_build/prod` is large for products that never release] → it is copied only when present.

## Migration Plan

1. Ship; the next publish into each slot copies the smaller set. Existing slot builds stay until they are swept (`sweep-idle-slots-and-workspaces`).
2. Rollback: revert; no data changes shape.

## Forward review

### Related changes

- `sweep-idle-slots-and-workspaces` (draft, this lane): removes the builds already on disk.
- `lagrange-hosting-owns-its-gateway`, `keep-a-sandboxs-workspace-on-its-gateway` (approved): where a workspace lives; this change does not touch it.

### Options

Two-way door: a revert restores the full copy.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Allow-list `dev` and `prod` (chosen) | ~15 lines | none | an unlisted env compiles cold once | ~15 |
| Copy only `dev` | ~10 lines | none | a release candidate compiles `prod` cold | ~10 |
| Copy nothing (`:replace`) | 0 | none | every publish compiles all deps | 0 |

Switch if: a product publishes through a third env; add it to the attribute.

### Load and time budget

Less to copy: the copy time falls with the bytes. No new process.

### Complexity

O(files in the copied envs).

### Resource bounds

The slot's size is bounded by `deps` plus two envs.

### Recursion and re-entry

None. The script removes the target's `_build` and `deps` first, as now, so a re-run is the same result.

### Failure and degraded mode

Any copy failure leaves a partial target and exits 0; the build then compiles what is missing. A script that cannot run returns `{:error, {:seed, ...}}`, which the publish logs and continues.

### Security and tenancy

A slot is one tenant's workspace; the seed copies inside one sandbox from its serving slot to its candidate slot and never across tenants. Copying less exposes nothing new.

### Public interface

None. `Candidate.seed_script/3` keeps its arity and its always-exit-0 contract; no option is added.

### Observability

The existing seed failure log (`{:error, {:seed, ...}}`) is unchanged. A slot's size is visible to `sweep-idle-slots-and-workspaces`' log.

### Second and third step

Second: the parallel reflink draft changes the copy primitive of D3 to a copy-on-write copy. Third: with cheap copies, a product could seed from the prebuilt set alone and drop `dev` from the list; the allow-list is where that is decided.

## Decision record

Decided by the orchestrator on 2026-12-06 from earlier owner answers: D1 stands. A slot is seeded with `dev` and `prod` and never `test`, `published` or a stray env. The owner's goal was "no copies the slot does not run"; a cold compile on every publish would hurt users, so the open question of D1 is closed.
