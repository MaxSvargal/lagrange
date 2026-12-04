## Context

`Ops.Canary.removed/2` runs in the canary step of Lagrange's prepush. For
a range that deletes a package it fetches each canary product, reads its
`mix.exs` files as code and refuses the push while one names the package.
Nothing reads a product's use of a single module.

Reuse record: `Ops.Canary` (`products/1`, `fetch/3`, `refuse/4`'s parallel
fetch and its unchecked and elsewhere lines), `Gatehouse.Graph.References`
(`walk/2`, `full_names/2` and `defined/1`, the AST read the copies check
uses), the packages' `api.snapshot` files (`platform/FR-061`), and the
upgraders' declared renames (`upgrade-a-product-that-does-not-compile-yet`).
New: the removed-module set and one source read per product.

## Decisions

### D1 The removed set

A module is removed by the range when either:

- a package's `api.snapshot` has a `module NAME` row at the base and none
  at the head; or
- a file a dependency build of a package compiles at the base defines it,
  and no such file at the head does. The files a dependency build
  compiles are those under the paths the package's `elixirc_paths/1`
  returns for `:dev` and `:test` when the package is a dependency,
  evaluated in a child `mix run --no-compile` inside a scratch project
  that depends on the package by path. This is what caught D8: the
  directory stayed, the path left the list.

The set is computed only when the range deletes a source file under
`packages/`, changes a package's `mix.exs` or changes an `api.snapshot`;
any other range skips the step. A name the head's upgraders rename is
left out.

### D2 The product read

For each canary product the step reuses the checkout `removed/2` already
fetches and walks every `.ex` and `.exs` file outside `deps/` and
`_build/` with `References.walk/2` under each removed module's top
namespace. A name the product defines itself (`References.defined/1`)
is its own module and passes. A match is a refusal line
`PRODUCT FILE:LINE names MODULE, which COMMIT removes`.

### D3 Not xref

xref answers the same question exactly, but needs each product compiled
at the pushed head, which is the 70-minute build the push gave up in
`run-the-product-canary-after-the-landing`. The AST read misses a module
reached only through a runtime-built name; the host canary after the
landing still finds that one.

### D4 A product out of reach

As `testing/FR-1043/S3`: a product that cannot be fetched is printed as
unchecked and does not refuse the push.

## Enforcement

The canary step of `mix prepush` (`ops/lib/gates.ex:298`), which
gatehouse's `pre-push` hook requires on a push to main.

## Risks

- A product pinned behind a module's removal but already off it passes,
  correctly; a product whose `main` still names it at a ref it will never
  raise past is refused until it drops the call. That is the point.
- The scratch project of D1 costs a few seconds per changed package;
  it runs only on ranges that can remove a module.

## Open questions

None.
