## ADDED Requirements

### Requirement: `testing/FR-1176` - a product in the Lagrange tree is built from the commit under test

The canary file SHALL accept a product declared by a directory of the
Lagrange checkout (`path:`) in place of a git source. The canary SHALL
copy that directory as the checkout's `HEAD` holds it into the
product's working directory under `tmp/canary/`, with no clone and no
git credentials, commit the copy in a repository of its own, and drop
the files the commit no longer holds while keeping the product's
`deps` and `_build`. It SHALL build that product with the steps,
results and `blocking:` rule of a cloned product (`testing/FR-295`),
with `LAGRANGE_PATH` set to the checkout and `GATEHOUSE_PATH` set to
the checkout's `packages` directory. The step's recorded input for such
a product SHALL be the directory's tree at `HEAD`, and the removed
package refusal (`testing/FR-1043`) SHALL read its `mix.exs` as it
reads a cloned product's. The canary file SHALL name the in-repo
example product `examples/gatehouse_phoenix` as blocking.

#### Scenario: an in-repo product builds from the commit with no clone {#testing/FR-1176/S1}
- **GIVEN** a checkout whose canary file declares `fixture: [path: "example"]`, and a file under `example/` that is not committed
- **WHEN** the canary runs, then runs again after a commit deletes a file under `example/`
- **THEN** each run prints `ok fixture test` with the Lagrange commit, the product sees `GATEHOUSE_PATH` as the checkout's `packages`, its working directory is the top of its own repository, the uncommitted file and the deleted file are absent, and `_build` stays

#### Scenario: a change to an in-repo product changes the step's input {#testing/FR-1176/S2}
- **WHEN** a commit changes a file under the product's directory
- **THEN** the canary's stamp names the directory's new tree, not the old one

#### Scenario: a removed package an in-repo product names {#testing/FR-1176/S3}
- **GIVEN** an in-repo product whose `mix.exs` names `gatehouse_openspec`
- **WHEN** the pushed range removes `packages/gatehouse_openspec`
- **THEN** the canary refuses and names the product's `mix.exs` line and the package

#### Scenario: the example product is a blocking canary product {#testing/FR-1176/S4}
- **WHEN** the canary reads Lagrange's own canary file
- **THEN** it names `example` with `examples/gatehouse_phoenix`, blocking, and that product's `mix.exs` takes its gatehouse packages from `GATEHOUSE_PATH`
