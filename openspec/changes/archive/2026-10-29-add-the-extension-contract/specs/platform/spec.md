## ADDED Requirements

### Requirement: `platform/FR-072` — a package contributes to a product through one extension contract

A package SHALL add supervised children, job queues, scheduled jobs,
capabilities, migrations and boot checks to a product only through the
extension contract, and a product SHALL run exactly the extensions its
declaration registers, the platform's services by default. A child, queue
or schedule whose extension requires a capability the product does not
hold SHALL NOT start. Two extensions declaring the same queue with
different limits, or claiming the same capability, SHALL stop the boot
naming both. An extension that requires a capability no registered
extension provides SHALL stop the boot naming the extension and the
capability. Kernel services SHALL always run and SHALL NOT be registered.
With no `extensions` section the registered set SHALL be billing, model
access and storage; an empty section SHALL register none.

#### Scenario: a registered extension starts {#platform/FR-072/S1}
- **WHEN** a product registers an extension declaring a child and a queue
- **THEN** the release starts both after the core children

#### Scenario: an unheld capability starts nothing {#platform/FR-072/S2}
- **WHEN** an extension's queue requires `:app_hosting` and the product does not hold it
- **THEN** the queue does not start, and the product's other queues do

#### Scenario: a module that is not an extension does not compile {#platform/FR-072/S3}
- **WHEN** a product's `extensions` section names a module that does not implement the contract
- **THEN** compilation fails naming the module and the declaring file

#### Scenario: conflicting queues stop the boot {#platform/FR-072/S4}
- **WHEN** two registered extensions declare `:maintenance` with limits 1 and 5
- **THEN** the boot stops naming both extensions and the queue

#### Scenario: a missing required capability stops the boot {#platform/FR-072/S5}
- **WHEN** a product registers a fixture extension that requires `:fixture_capability` and no registered extension provides it
- **THEN** the boot stops with one message naming the fixture extension and `:fixture_capability`

#### Scenario: no section runs today's set, an empty section the kernel only {#platform/FR-072/S6}
- **WHEN** one product declares no `extensions` section and another declares an empty one
- **THEN** the first starts the billing, model access and storage children and queues, as `children/3` does today
- **AND** the second starts only the kernel prefix, the engine and the kernel services

#### Scenario: an extension named twice does not compile {#platform/FR-072/S7}
- **WHEN** a product's `extensions` section names `Lagrange.Billing.Extension` twice
- **THEN** compilation fails naming the module and the declaring file

#### Scenario: an invalid extension config key stops the boot {#platform/FR-072/S8}
- **WHEN** an extension's `config_keys/0` declares `rates` as a string and the product sets it to a list
- **THEN** the boot stops naming the extension, the key and the expected type

#### Scenario: a stale `ash_domains` list warns and boots {#platform/FR-072/S9}
- **WHEN** a product's `ash_domains` app env omits a domain a registered extension declares
- **THEN** the release boots
- **AND** logs one warning naming the missing domain and the extension

#### Scenario: an unregistered extension's queued jobs wait {#platform/FR-072/S10}
- **WHEN** a product stops registering an extension while jobs sit `available` on its queue
- **THEN** those jobs are neither run nor discarded
- **AND** the boot logs one warning naming the queue and its job count
