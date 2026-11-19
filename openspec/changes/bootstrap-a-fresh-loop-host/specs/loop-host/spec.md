## ADDED Requirements

### Requirement: `deployment/FR-436` - an empty mirror is seeded from the workstation's checkout a row names

A loop repository row MAY name `seed`, a checkout on the workstation (absolute, or relative to the host repository root), and `seed_ref`, a ref in it (default the row's `branch`). When that row's mirror holds no ref, the converge SHALL push `seed_ref` from the workstation to the mirror as `refs/heads/<branch>`, receiving as the mirror owner and without the workstation checkout's push hooks (the ref is copied as it is), and SHALL NOT warn that the mirror is empty. A mirror that holds a ref SHALL NOT be pushed, and a second converge SHALL change nothing.

#### Scenario: an empty seeded mirror gets its branch and a filled one is left alone {#deployment/FR-436/S1}
- **GIVEN** a row with `seed` and `seed_ref` and an empty mirror
- **WHEN** the converge runs, the seed ref moves on, and the converge runs again
- **THEN** the first run leaves the mirror's branch at the seed ref's first commit, and the second changes nothing and leaves that branch where it was

### Requirement: `deployment/FR-437` - bootstrap turns a root-only host into a converged loop host

`bootstrap.sh` SHALL accept a host repository whose `ops/host.exs` declares `kind: :loop_host` without a release or a product.env. The admin account SHALL be `ADMIN_USER`, else the product.env's `LAGRANGE_ADMIN_USER`, else the first `ansible_user` of the host's inventory; with none it SHALL stop naming the three. After the account and its sudo are proven, it SHALL run `mix host.converge` from the host repository on the workstation and SHALL NOT ship a playbook to the host.

#### Scenario: a loop host gets its inventory account and a converge from the workstation {#deployment/FR-437/S1}
- **GIVEN** a loop host repository whose inventory names `ansible_user: looper`, and no release or product.env
- **WHEN** `bootstrap.sh --root <repo> <ip>` runs
- **THEN** the account `looper` is made and proven with `sudo -n true`, `mix host.converge` runs in the repository, and nothing is copied to the host

### Requirement: `deployment/FR-438` - the loop owner gets the agent CLI at its pin

The converge SHALL install `@anthropic-ai/claude-code` at `lagrange_loop_agent_cli_version` into the loop owner's `~/.local`, as the owner, when `~/.local/bin/claude` is absent, and SHALL leave an installed one alone. Signing it in stays a person's step.

#### Scenario: an owner without the CLI gets it, and a second converge installs nothing {#deployment/FR-438/S1}
- **GIVEN** a loop owner with no `~/.local/bin/claude`
- **WHEN** the converge runs twice
- **THEN** the first run installs the pinned CLI as the owner into `~/.local`, and the second runs no install

### Requirement: `deployment/FR-440` - a product the installer sets up can run its loop setup

`mix lagrange_gen.install` SHALL add `lagrange_loop` (`only: [:dev, :test]`, `runtime: false`, a path beside the resolved `lagrange_gen` when there is one) next to `gatehouse` and `gatehouse_openspec`, so `mix lagrange.loop setup` exists in the product's checkout on a loop host. A product that already declares it SHALL keep its declaration.

#### Scenario: a product gets the loop package beside the gates {#deployment/FR-440/S1}
- **GIVEN** a bare product
- **WHEN** `mix lagrange_gen.install` runs
- **THEN** its `mix.exs` declares `lagrange_loop` with `only: [:dev, :test]` and `runtime: false`
