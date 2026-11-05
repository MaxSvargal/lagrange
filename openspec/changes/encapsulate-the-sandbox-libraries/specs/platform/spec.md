## ADDED Requirements

### Requirement: `platform/FR-132` — a product reaches an encapsulated library through the platform

A Lagrange package SHALL declare, in its package metadata, the libraries it
encapsulates. A product's `lib`, `test` and `config` SHALL NOT name a module
of a library that a package the product depends on declares encapsulated. The
product's `precommit` SHALL refuse such a reference, naming the file, the
line, the module and the package that encapsulates it. The dependency itself
is `platform/FR-105`'s.

#### Scenario: a reference in lib is refused {#platform/FR-132/S1}

- **WHEN** a product module calls a module of an encapsulated library
- **THEN** the step fails naming the file, the line, the module and the package that encapsulates the library

#### Scenario: a mechanism double in a test is refused {#platform/FR-132/S2}

- **WHEN** a product test declares a behaviour or builds a struct of an encapsulated library
- **THEN** the step fails naming that file and line

#### Scenario: a module named in config is refused {#platform/FR-132/S3}

- **WHEN** a product config names a module of an encapsulated library as a key or a value
- **THEN** the step fails naming that file and line

#### Scenario: a product whose packages declare nothing passes {#platform/FR-132/S4}

- **WHEN** no package the product depends on declares an encapsulated library
- **THEN** the step passes whatever the product names

#### Scenario: prose naming the module passes {#platform/FR-132/S5}

- **WHEN** the module's name appears only in a string, a comment or a doc
- **THEN** the step passes

### Requirement: `platform/FR-133` — the platform answers what a product asked a sandbox library

The platform SHALL answer, through its own functions, each question a product
asked a sandbox library directly: whether the host's container runtime is
available, the type of a sandbox's status, the sentence for a refused network
allowlist, the parse of an allowlist, a host program confined to one
directory with no network, the stored placeholder a rehearsal export writes
over a credential, and a stack's mechanism named `beam`, `gateway` or
`docker` rather than as a module. A product's runtime SHALL set a sandbox
library's settings through the name table (`platform/FR-087`), never under
the library's own keys.

#### Scenario: container runtime availability follows the configured runtime {#platform/FR-133/S1}

- **WHEN** the configured container runtime answers that it is unavailable
- **THEN** the platform answers `false`, and `true` when it answers available

#### Scenario: a refused allowlist has one sentence {#platform/FR-133/S2}

- **WHEN** a provisioning failure carries a refused network allowlist
- **THEN** the platform answers the sentence naming the refused entries
- **AND** answers nothing for a failure that is not an allowlist refusal

#### Scenario: a stack named beam runs on the gateway when one is configured {#platform/FR-133/S3}

- **WHEN** the mechanisms name a stack `beam` and a gateway socket is configured
- **THEN** the stack's mechanism is the gateway client
- **AND** without a socket it is the in-process mechanism, and `docker` is the container mechanism

#### Scenario: a host program is confined or the part that cannot be is named {#platform/FR-133/S4}

- **WHEN** a product confines a program to a directory with no network
- **THEN** it receives the command, arguments, directory and environment to launch
- **AND** on a host that cannot enforce a part, it receives that part and the detail

#### Scenario: the rehearsal placeholder holds no credential {#platform/FR-133/S5}

- **WHEN** a product writes the placeholder over a stored credential
- **THEN** reading the column back under the current key yields the placeholder, not a credential

#### Scenario: the name table carries the sandbox settings {#platform/FR-133/S6}

- **WHEN** the environment names the mechanisms, the gateway socket, the credential key, the toolchain, the prewarm set and the browser root
- **THEN** the runtime config carries each under the library's key with the product writing no line of its own
- **AND** a gateway socket that is not a socket on the host is left out
