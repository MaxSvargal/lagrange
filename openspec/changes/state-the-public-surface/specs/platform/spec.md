## ADDED Requirements

### Requirement: `platform/FR-088` — a module is published only by saying so

A package's module SHALL count as public or extension only when it carries that tag. Every other module SHALL count as internal. The tier task SHALL list what a product may name, by package.

#### Scenario: an untagged module with a moduledoc {#platform/FR-088/S1}
- **WHEN** a product names a module with a text moduledoc and no tag
- **THEN** the gate counts one internal reference

#### Scenario: the listing {#platform/FR-088/S2}
- **WHEN** a person asks the tier task for the surface
- **THEN** it prints each public and extension module by package, and no other module

### Requirement: `platform/FR-092` — a default change shows what it would cost first

The tier task SHALL list the modules a given product names that are not tagged, with the files naming them.

#### Scenario: a product naming an untagged module {#platform/FR-092/S1}
- **WHEN** the task runs in a product whose code names an untagged module
- **THEN** it prints that module and each file, and changes nothing
