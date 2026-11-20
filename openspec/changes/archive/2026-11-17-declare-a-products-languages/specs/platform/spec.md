## MODIFIED Requirements

### Requirement: `platform/FR-035` — a product declares the facts the platform serves it by

A platform service SHALL NOT enumerate the facts of one product. A release
holds one product, named in configuration, and that product SHALL declare:

- its identity: name, theme, default currency and payment provider;
- its notification subjects, each with its sender and its default;
- its notification channels, each with its adapter;
- its guidance kinds, in the order the person is asked;
- its languages beyond English, each with its name in itself and in English;
- its meters;
- its inbound webhook sources and their verifiers.

Plans and prices are not declared. They are billing records the product
seeds, and an operator can change them without a deploy. Deployment values
are not declared either. Domains, sender address, legal details and
credentials come from the release's runtime configuration, so one product
can run in several places without a code change. There is no separate brand
concept: a product's identity is part of its declaration.

A declaration that names a missing module, or a subject or kind the
platform already owns, SHALL fail the product's compilation, naming the
value and the file. The platform SHALL read the declaration at run time.
No platform module compiles against a product, so changing a declaration
recompiles no platform module.

A write of a subject or kind that the product does not declare SHALL be
refused, naming the field. A stored row that holds a value the product no
longer declares SHALL be kept and still read. The person sees their other
preferences and notifications unchanged, the row is skipped where it would
be acted on, and the skip is logged once with its value.

A notification SHALL be delivered through a channel port, on the
channels the product declares. Email is the only channel this change
provides.

#### Scenario: Axonn's declaration reproduces today's lists {#platform/FR-035/S1}
- **WHEN** the builder's release boots
- **THEN** the declared notification subjects, guidance kinds, meters and inbound sources equal today's, in today's order
- **AND** every mail Axonn sends today goes to the same recipients with the same content, from the sender address in runtime configuration

#### Scenario: a declaration that collides with the platform does not compile {#platform/FR-035/S2}
- **WHEN** a product declares the notification subject `:member_joined`, which the platform owns
- **THEN** the product's compilation fails
- **AND** the error names the subject and the declaring file

#### Scenario: an orphaned preference is tolerated {#platform/FR-035/S3}
- **WHEN** a person's notification preference names a subject the product no longer declares
- **THEN** reading their preferences returns the others unchanged and does not raise
- **AND** the notification path skips the orphaned row and logs its subject once

#### Scenario: the platform does not compile against the product {#platform/FR-035/S4}
- **WHEN** the compile-time dependency graph of the umbrella is computed
- **THEN** no platform module has a compile-time dependency on a product module
- **AND** adding a subject to the product's declaration recompiles no platform module

#### Scenario: a declared language needs no platform change {#platform/FR-035/S5}
- **WHEN** a product adds `locale :zh, name: "中文", english: "Chinese"` to its declaration
- **THEN** `zh` is a value a person's language can hold, labelled "中文", and a run in `zh` names Chinese to the model
- **AND** no platform module is recompiled and no platform file changes

#### Scenario: a language declared twice does not compile {#platform/FR-035/S6}
- **WHEN** a product declares `en`, or declares one language twice
- **THEN** the product's compilation fails, naming the language and the declaring file
