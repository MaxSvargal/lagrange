## ADDED Requirements

### Requirement: `testing/FR-307` — declared and used registry keys agree

The gate SHALL compare, for Oban queues, config keys, runtime environment
variables and test subjects, the keys each registry declares with the keys
code uses, SHALL fail on a key declared and never used or used and never
declared unless the baseline holds it, and SHALL fail on a worker that
runs on a queue only another extension declares.

#### Scenario: a worker on another extension's queue fails {#testing/FR-307/S1}
- **WHEN** a platform worker declares `queue: :hosting_reconcile` and only the hosting extension declares that queue
- **THEN** the step fails naming the worker and both extensions

#### Scenario: a key set and never read fails {#testing/FR-307/S2}
- **WHEN** `config/config.exs` sets a key no code reads
- **THEN** the step fails naming the key and its location

#### Scenario: an env var missing from the template fails {#testing/FR-307/S3}
- **WHEN** `runtime.exs` reads an env var the env template does not list
- **THEN** the step fails naming the variable

#### Scenario: a test of a deleted module fails {#testing/FR-307/S4}
- **WHEN** a test file names a module that is no longer compiled
- **THEN** the step fails naming the file and the module
