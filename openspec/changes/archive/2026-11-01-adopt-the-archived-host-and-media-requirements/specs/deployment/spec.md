## ADDED Requirements

### Requirement: `deployment/FR-075` — each host account is named once
Each host account that serves, builds, cuts over or runs the gateway SHALL be named once, in the Ansible inventory, and rendered to `/etc/<product>/accounts.env` on the host; the host scripts (a product's own and `packages/lagrange_host/priv/bin`) SHALL read account names from that file and SHALL NOT restate them.

#### Scenario: a renamed build account reaches every script {#deployment/FR-075/S1}
- **WHEN** the build account's name changes in the inventory and the host converges
- **THEN** the deploy's build, the graders and the release stages run as the new account with no script edited

#### Scenario: a restated name is refused {#deployment/FR-075/S2}
- **WHEN** a host script assigns an account name literally
- **THEN** precommit fails naming the file and line

### Requirement: `deployment/FR-076` — one helper runs a command as a host account
`lagrange-as <account> <command>` SHALL run the command as that account with its own groups and `HOME`, under the pinned toolchain, with mise's state and cache under that `HOME`; the host scripts (a product's own and `packages/lagrange_host/priv/bin`) SHALL switch accounts only through it.

#### Scenario: the build account runs the toolchain {#deployment/FR-076/S1}
- **WHEN** root runs `lagrange-as` for the build account on a host whose toolchain the serving account installed
- **THEN** the command runs under the pinned Elixir and records mise's trust under the build account's home, and no file under another account's home is written

#### Scenario: a raw account switch is refused {#deployment/FR-076/S2}
- **WHEN** a host script calls `setpriv` or `sudo -u`
- **THEN** precommit fails naming the file and line

### Requirement: `deployment/FR-077` — a push deploy converges on the commit it ships
`deploy.sh --push` SHALL check the commit out on the host before it converges the host roles, SHALL stop when the converge fails, and every `git` call the host half makes as root SHALL succeed on a checkout the build account owns.

#### Scenario: the prebuilt set is built from the shipped lock {#deployment/FR-077/S1}
- **WHEN** a push deploy ships a commit that changes the lock of the prebuilt dependency set
- **THEN** the prebuilt set the converge builds is resolved from that commit's lock

#### Scenario: a failed converge stops the deploy {#deployment/FR-077/S2}
- **WHEN** a host role fails during a push deploy's converge
- **THEN** the deploy exits non-zero before building, naming the failed task, and the running release is untouched

### Requirement: `deployment/FR-078` — the host half of a deploy is rehearsed before production
A Molecule scenario SHALL run `deploy.sh --host` as root against a checkout owned by the build account, through the build, on a host converged by the same roles as production.

#### Scenario: an account mismatch fails the rehearsal {#deployment/FR-078/S1}
- **WHEN** a role leaves a path the build needs owned by an account other than the build account
- **THEN** the rehearsal fails at the build step, naming the path

### Requirement: `deployment/FR-086` — each release slot's environment is rendered from one slot table
Each release slot's environment file SHALL be rendered by the host roles from one template and one slot table in the inventory, which names each slot's port base and distribution port; a slot's peer node SHALL be derived from the table, and no slot environment file SHALL be kept in the repository. The test that boots two peers with the slots' `ERL_ZFLAGS` SHALL read the rendered files.

#### Scenario: a slot's ports come from its table row {#deployment/FR-086/S1}
- **WHEN** a slot's port base changes in the slot table and the template is rendered
- **THEN** that slot's file carries the new ports, the other slot's file names it as its peer node, and no other file changes

#### Scenario: a flag erl cannot parse fails the slot nodes test {#deployment/FR-086/S2}
- **WHEN** the template quotes the peer node list in `ERL_ZFLAGS` with single quotes
- **THEN** the slot nodes test fails because a peer refuses to boot or the two do not connect

## MODIFIED Requirements

### Requirement: `deployment/FR-016` — a secret reaches a process without passing through a file anything else can read

Credentials MUST be delivered to the platform, the edge and the databases as
systemd credentials or as files owned by the consuming account with mode `0600`,
and MUST NOT appear in a unit file, in a world-readable `EnvironmentFile`, in
a command line, or in the repository. The one exception is the secret escrow:
the repository MAY hold it, and every value in it MUST be encrypted to keys
held neither on the host nor in the repository.

The sandbox side of this is already solved and is not restated here:
`ExSandbox.Hardening.Linux` launches tenant processes under `env -i` with an
allowlist, and refuses a `granted_env` carrying any of `SECRET`, `PASSWORD`,
`DATABASE_URL`, `API_KEY`, `TOKEN`, `CREDENTIAL`, `PRIVATE_KEY`,
`RELEASE_COOKIE` or `ERLANG_COOKIE` as a substring. What this requirement
covers is the other half — how the value reaches the platform in the first
place — where nothing in the codebase is positioned to enforce anything.

#### Scenario: no secret is readable by an account that does not need it {#deployment/FR-016/S1}

- **WHEN** every file the provisioning run placed is enumerated with its mode
  and owner
- **THEN** no file containing a credential is readable by any account other than
  the one whose process consumes it

#### Scenario: the release's cookie is not a constant {#deployment/FR-016/S2}

- **WHEN** the running node's distribution cookie is compared with the one in
  the built artifact's `releases/COOKIE`
- **THEN** the running value came from the host, not from the build

#### Scenario: the escrow in the repository holds no plaintext value {#deployment/FR-016/S3}

- **WHEN** every tracked file in the repository is read
- **THEN** the only file holding a platform secret is the escrow, and every
  secret value in it is ciphertext
- **AND** the check fails naming the file and the key of any value that is not
