## ADDED Requirements

### Requirement: `platform/FR-255` - an incubating package is its product's tier and names no product module

`ops/layers.exs` MAY hold `incubating: %{"packages/NAME" => PRODUCT_KEY}`.
A file under a listed directory SHALL be owned by the layer and key the
declaration gives it, which SHALL be the named product's (`platform/FR-044`);
a listed directory that the product's rows do not cover SHALL be reported.
A reference from such a file to a module defined by any other file of its
own product, or of another product, SHALL be a violation naming the file
and the module, of kind `:incubating` for its own product and `:sideways`
for another. A reference to a public module of another incubating package
of the same product SHALL NOT be a violation. The `layers` gate SHALL
also report a listed directory that has no `mix.exs` or no `test`
directory. A product file MAY name a public or extension module of an
incubating package (`platform/FR-060`). Removing a row from `incubating:`
and listing the directory under `capability` SHALL change no violation
count when no file of the package changed.

#### Scenario: an incubating file naming a product module is a violation {#platform/FR-255/S1}
- **GIVEN** product `shop` with a listed incubating directory and one product module outside it
- **WHEN** a file of the directory names the product module, and another names a public module of a second incubating directory of `shop`
- **THEN** the layer check reports one `:incubating` violation, naming the first file and the module

#### Scenario: a product file naming the incubating package passes {#platform/FR-255/S2}
- **WHEN** a file of product `shop` outside the directory names a public module and an internal module of the incubating package
- **THEN** the layer check reports only a `:private` violation for the internal one

#### Scenario: a directory that is not a tested Mix project is reported {#platform/FR-255/S3}
- **GIVEN** three listed directories: one with `mix.exs` and `test`, one with no `test`, one with no `mix.exs`
- **WHEN** the `layers` gate runs
- **THEN** it reports the second and the third, naming each directory and what is missing, and not the first

#### Scenario: moving to a capability changes only the declaration {#platform/FR-255/S4}
- **GIVEN** an incubating package whose files name no product module
- **WHEN** its row moves from `incubating:` to `capability` with no file changed
- **THEN** the layer check reports the same violation count, and a product file naming its public module still passes
