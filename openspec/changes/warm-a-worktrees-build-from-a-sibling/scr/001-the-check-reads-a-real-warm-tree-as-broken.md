# SCR-001: the check's two rules read a real warm tree as broken

Status: accepted

Recommended: accept; narrow `testing/FR-1327` to a link into `deps/` and to a native dependency whose `priv/` holds no file.

## Trigger

Signature: spec cannot be met as written
Criterion: `testing/FR-1327`, scenarios S2 and S3
Iterations affected: 1 (lane `warm-worktree`, 2026-11-17)

## Current text

> exit 1 naming each dependency and its fix when a link's target is missing or a native dependency holds no shared object (`.so`, `.dylib` or `.dll`) in `deps/<dep>/priv` or the `_build` side.

## Why the text cannot be met

Run on this repository's warm tree, the text as written named ten dependencies of a tree that compiles and passes:

- `muontrap`, `ex_sandbox`, `mix_audit` hold `c_src` or a `Makefile` and build a port executable or nothing into `priv/`, never a `.so`.
- `bcrypt_elixir` and `lazy_html` build their `.so` into `_build/<env>/lib/<dep>/priv`, a real directory.
- `lagrange_fonts` and `lagrange_platform` are path dependencies whose `_build` `priv` link points at a `priv/` their package never made; Mix leaves that link dangling on purpose.

## Fault layer

Spec

## Proposed replacement

> exit 1 naming each dependency and its fix when a `_build/*/lib/*/` link whose target is under a `deps/` directory is missing, or a native dependency has a `priv/` that holds no file at all, in `deps/<dep>` and in each build's `priv/`.

The implementation (task 1.1) does this; S2 and S3 hold as written, since S3's `priv/` is empty and S2's link goes into `deps/`. A native dependency whose `priv/` is absent and was never built is named by the warm command's compile step, not by the check.

## Behavior change?

**NO**

The implementation of task 1.1 already does what the replacement says; `testing/FR-1327/S1` to `S5` hold as written.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] contract.yaml (no change: the ids and tests of `testing/FR-1327/S1` to `S5` stand)
- [x] specs/testing/spec.md (the replacement text in `testing/FR-1327`)
- [x] design.md (D1 states the two rules)
- [x] tasks.md (no change: 1.1 already implements the replacement)
- [x] tests for `testing/FR-1327/S1` to `S5` (unchanged)

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: accepted as recommended; on this repository's warm tree the wider text named ten dependencies of a tree that compiles and passes, so only the narrowed rules let the check run first in a gate.
