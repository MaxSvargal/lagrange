## Context

Engine holds examples DSL 23, conformance 12, kit core 11, generated-app harness 3, fixture product 1 and port fake 1. Engine's `files` omits `test/support` (`mix.exs:20`). Callers: engine 125 test files, kernel 113, hosting 11, storage 10, model access 24, admin kit 18. No non-test caller exists in Lagrange. Tier and surface read `lib/**` (`tier.ex:22`, `graph/surface.ex:37`, `references.ex:191`), and leaving `lib` breaks `.gatehouse.exs:72,144` and `ops/lib/kit_surface.ex:94` unless they follow.

## Goals / Non-Goals

**Goals:** a release and a snapshot hold only production code.

**Non-Goals:** reducing test code.

## Decisions

### D1. A directory per owner

`test_kit/` in each owning package, in `elixirc_paths(:test)` and `package.files`. This keeps the owner's privileged access, needs no new package, and avoids the Mix cycle. Rejected: `lagrange_test_kit` taking them all, which the cycle rules out and which would also make it depend on everything. Rejected: `test/support`, since a dep's `test/support` is not meant to be shipped and engine excludes it.

### D2. A dep compiles its `test_kit/` under the product's test env

`env: Mix.env()` on path deps is what makes this work, so the lines stay. Task 1.2 proves it with Reelsberry at a path dep, and a release build proves the other half.

### D3. Kits have their own listing

Moved modules go in `test_kit.snapshot`, read by the same `Gatehouse.Api`. A kit is still a surface, since 568 Axonn tests rely on it, so it keeps breaking rules.

### D4. Enforcement

| Rule | Mechanism |
|---|---|
| No test code in `lib` | Source rule on `Mix.env() == :test` wrapping a `defmodule`, in `precommit` |
| Not in a release | `FR-928/S3` |

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `elixirc_paths(:test)` | Adopted. It is the Mix convention. |
| `LagrangeTestKit` | Stays as the shared kit. Package-owned kits stay with their owners. |
| `Gatehouse.Api` | Extended for the second listing. |
| `ops/lib/kit_surface.ex` | Follows the new path. |

## Risks / Trade-offs

- [A path dep's `test_kit` fails to compile under a product's env] → Task 1.2 proves this first, and if it fails, the change stops.
- [`Application` code branches on these modules at runtime] → Task 1.1 greps `lib` for each moved module. A production caller stops that move.

## Migration Plan

Move package by package, smallest first, with storage first and engine last. Each move is a verifiable commit. Rollback is a revert per package.

## Open Questions

None that change what gets built.
