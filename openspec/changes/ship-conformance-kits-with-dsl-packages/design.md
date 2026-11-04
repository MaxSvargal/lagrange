## Context

See proposal.md, Why. Each derived kit was built for one declaration and
found its own home and entry point. The forms check of `testing/FR-011`
is a fixed list of six.

## Goals / Non-Goals

Goal: adding a declaration-backed kit costs one module and one line in its
extension; a product adds one test file per group of domains. Non-goals:
see the proposal.

## Decisions

### D1. Kits are found by behaviour, and each kit decides what applies

A kit implements `LagrangeTestKit.Law`; the laws suite lists the modules
of the app and its dependencies that declare it and asks each for the
laws of each resource. The kit reads the resource through its own
introspection (actions carrying `RequireState`, a declared invariant, a
screen over it). Not every declaration is a Spark extension (`RequireState`
is an Ash change), so the link cannot live on the extension. Alternatives:
a registry in configuration (rejected: a product forgets it, and principle
XIII.5 says behaviour is code); naming the kit on each extension (rejected
for the reason above).

### D2. Walk domains, not resources

`TenantIsolation.assert_isolated/2` already walks a product's domains; the
laws suite does the same so a new resource is covered on the next
compile. Per-resource `use` lines stay possible through each kit's own
entry point.

### D3. Kits ship in the owner's `test_kit/`, compiled in test only

A kit lives where `take-test-code-out-of-lib` puts a package's test code:
`test_kit/` in the owning package, in `elixirc_paths(:test)` and in
`package.files` (`testing/FR-928`). A product's test build reaches it
through `env: Mix.env()` on the dependency, which that change keeps for
other reasons. `LagrangeTestKit.Law` lives in `lagrange_test_kit`, an
`only: :test` dependency (`lagrange_resource/mix.exs:57`), so a kit
compiled in `lib` would name a behaviour the production build lacks and
put test code into a release. Rejected: kits in `lib`, compiled always.
Alternative kept for heavy kits: a kit may live in `lagrange_test_kit`
itself.

### D4. Coverage is a ceiling, not a wall

A product adopting the laws suite starts with every unwalked domain on its
ceiling and lowers it; the same shape as the hand-written count of
`testing/FR-011`. The row is report-only (`testing/FR-059`): over it the
step ends `warned`. When `give-every-ratchet-an-owner-and-an-end` lands,
the row takes a declared kind with its owner and headroom like every
other limit row; this change adds no rule of its own for it.

### D5. The report lives in the test form check

The form check already classifies every test file of an app, so it knows
which files are laws suites and which domains they walk. Putting the
report in `mix openspec.check` would make that check load the app's
modules to ask the kits. Rejected.

### D6. Tenant isolation stays its own entry point

`LagrangeTestKit.TenantIsolation.assert_isolated/2` proves one property
over all of a domain's isolated resources at once, and a product calls it
once per domain. As a law kit it would emit one law per resource for the
same call. It is kept as it is; see proposal.md, Non-Goals.

## Reuse record

- `Lagrange.Resource.Test.Transitions`: becomes the first kit unchanged
  in behaviour.
- `LagrangeTestKit.TenantIsolation`: its domain walk is the model; it is
  not registered as a kit in this change.
- `Lagrange.Ports.Conformance` registry (`@conformance` accumulated
  attribute): examined as a registry model; it registers per test file,
  this registers per declaration.
- `LagrangeWeb.Surface.Test`: examined; keys `surface:<renderer>:<declaration>/<check>`
  set the subject key shape.
- `Lagrange.Examples`: stays its own form.
- `stream_data`: generator, unchanged.

## Risks / Trade-offs

- [A walked domain makes a slow suite] → each kit's laws are ordinary
  tests and run `async` where the kit allows; a kit states it.
- [Two entry points to one kit] → the old `use` is an alias of the laws
  path for one kit, so both derive the same tests with the same keys.

## Enforcement

Laws are ordinary ExUnit tests registered at compile time by
`use LagrangeTestKit.Laws`, so `mix test` runs them in every gate that
runs tests. Kit discovery is by behaviour, so a kit cannot be left out of
a configuration. The coverage report is a step of the test form check.

## Open Questions

None.
