## Context

The canary (`testing/FR-295`, `Ops.Canary`) fetches each product in
`ops/canary.exs`, builds it against the Lagrange checkout being pushed,
and reports. It never fails the push, because a product can be red for
its own reasons, and a framework push should not wait on a product's
owner. One case is not a product's own reason: the framework removed a
package the product depends on. Every product build after that push
fails, and the framework is the only side that can know beforehand.

## Decisions

### D1. Removed packages are a static check, before the build

The pushed range is `@{push}..HEAD`, or the remote's `main`..HEAD when
there is no upstream. `git diff --name-status --diff-filter=DR` over
that range under `packages/` gives the removed or renamed package
directories. Each package's OTP app name is read from its `mix.exs` at
the range's base. The check then reads the `mix.exs` files of each
fetched canary product and matches `{:<app>,` in the deps lists through
`Code.string_to_quoted/1`, not by regular expression. A match refuses
the push. The canary already fetches the products into its working
directory, so the check adds no fetch. It needs no build, so it also
answers when `LAGRANGE_CANARY=0` skips the build.

Alternatives: run the canary build and refuse on any failure (rejected:
`testing/FR-295` keeps a product's own red from blocking the framework);
check only `path:` deps (rejected: a `git:` dep on a removed package
breaks the same way on the product's next `deps.update`).

### D2. A missing Breaking entry is named, not enforced

`git diff` over the range for each changed package's `CHANGELOG.md`
finds whether a line was added under `### Breaking`. When a product
fails, the report adds the packages without one. It is a report,
because a failing product may be failing for its own reasons, and only
a reader can tell.

## Reuse record

- `Ops.Canary` (`products/1`, `run/3`, `report/2`) and `ops/canary.exs`.
- `.githooks/pre-push` and `mix prepush`'s `canary` step in
  `ops/lib/gates.ex:106-110`.
- `Code.string_to_quoted/1` for reading `mix.exs`, as the upgrade steps
  read product files.
- The package CHANGELOGs' `## Unreleased` / `### Breaking` layout.

## Enforcement

- `testing/FR-1026/S1` builds a fixture range and a fixture product and
  expects a refused push.
- The canary's tests cover the Breaking report (`testing/FR-1027`).
- The pre-push hook already runs `mix prepush` for `main`, so the check
  needs no new hook.

## Risks / Trade-offs

- **A product out of reach.** It is reported as unchecked, and the push
  goes on. Refusing a person's push because a remote is down fails the
  person for a defect the platform can tolerate.
- **Local `main` stays unpushable until the products move.** That is the
  point: the refusal says which edit unblocks it.

## Open Questions

None.
