## ADDED Requirements

### Requirement: `deployment/FR-2233` - a named host account reads product databases and nothing else

The `databases` role SHALL, for each row `{account, databases}` of `lagrange_db_readers` whose account exists on the host, make the account's peer login with no attribute and no password, set its `default_transaction_read_only` to on, and grant it in each named database that exists CONNECT, USAGE on `public`, SELECT on the tables and sequences of `public`, and SELECT on those the database owner creates later. It SHALL grant nothing that writes. A row with `state: absent` SHALL drop the account's grants in each named database and then its login. An account the host lacks or a database that does not exist SHALL be skipped with a message, and the converge SHALL go on.

#### Scenario: a reader reads, now and later, and writes nothing {#deployment/FR-2233/S1}
- **GIVEN** a row naming an existing account and two existing databases
- **WHEN** the role converges
- **THEN** the account's login holds no attribute and no password, its transactions are read-only by default, and in each database it holds CONNECT, USAGE on `public`, SELECT on tables and sequences, and default SELECT for the database owner, and no write privilege

#### Scenario: a removed reader loses its grants and login {#deployment/FR-2233/S2}
- **GIVEN** a row with `state: absent` for an account that holds a reader login
- **WHEN** the role converges
- **THEN** the account's grants are dropped in each named database and its login is dropped

#### Scenario: what the host lacks is skipped {#deployment/FR-2233/S3}
- **GIVEN** a row naming an account the host lacks, and a row naming a database that does not exist
- **WHEN** the role converges
- **THEN** each is reported and skipped, and the converge does not fail
