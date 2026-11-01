## ADDED Requirements

### Requirement: `testing/FR-087` — an agent signs its browser in without a password
`mix lagrange.dev.sign_in` SHALL print a link that signs a browser into the studio as the account `--email` names (default `agent@example.test`), creating and confirming the account when absent, with no password typed or printed. The link SHALL sign in once and SHALL expire five minutes after it is printed. The task SHALL be compiled in `:dev` and `:test` only.

#### Scenario: the printed link signs the browser in {#testing/FR-087/S1}
- **WHEN** the task runs with `--url http://localhost:4000` and a browser opens the printed link
- **THEN** the session is signed in as the account, and `/organizations` then redirects into `/workspace`

#### Scenario: a spent link signs nobody in {#testing/FR-087/S2}
- **WHEN** a second browser opens a link that was already opened
- **THEN** that session is not signed in

#### Scenario: the link expires {#testing/FR-087/S3}
- **WHEN** the link's token is read
- **THEN** its purpose is `sign_in` and it expires 300 seconds after it was issued

#### Scenario: the task is absent from production {#testing/FR-087/S4}
- **WHEN** the kit's compile paths are read for `:prod`
- **THEN** they hold no `dev/mix_tasks`, and in `:test` the task is loaded
