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
- **WHEN** a product registers billing without metering
- **THEN** the boot stops with one message naming `Lagrange.Billing` and the `:metering` capability
