## ADDED Requirements

### Requirement: `testing/FR-311` — a test installs a sandbox mechanism double

The hosting test kit SHALL ship one `ExSandbox.Mechanism` double that a test
installs for itself and the processes it starts. The double SHALL record
every callback it is asked, in call order, with the sandbox it was handed,
and SHALL answer healthy, failing, or failing once per callback and sandbox,
as the test chose.

#### Scenario: a healthy double reports what it was asked {#testing/FR-311/S1}
- **WHEN** a test installs the double and provisions, starts and destroys a sandbox through it
- **THEN** the sandbox's status follows each step, and the double lists those calls in order with the sandbox each was handed

#### Scenario: a failing double fails until healed {#testing/FR-311/S2}
- **WHEN** the double is installed `:failing`, `:healing`, or told to fail the next call of a callback
- **THEN** the calls fail as chosen and succeed after `heal/0`, after their first attempt, or after the one failure

#### Scenario: the double belongs to the test that installed it {#testing/FR-311/S3}
- **WHEN** a test installs the double
- **THEN** a process the test started sees it and a process outside the test does not

#### Scenario: an environment needs no registered stack {#testing/FR-311/S4}
- **WHEN** a test tagged `given: [:sandbox]` runs, or a test builds an environment with no stack registered
- **THEN** the double is installed and the environment's stack is the double's
