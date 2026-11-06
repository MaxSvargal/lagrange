## Why

A team host serves several people, each driving their projects' loops
from their own chat over MCP through SSH (`coding-loop/FR-009`, design
of `drive-a-loop-from-a-chat-within-limits`). `know-who-drives-the-loop`
(on `lane/team-loop`) says a person is the SSH Unix account they arrive
as, and `deployment/FR-244` owns how that account reaches a tenant's
loop: the rights rows and the rights file
`/etc/lagrange/loop/<tenant>/persons.json`, the wrapper
`/usr/local/bin/lagrange-loop` with `lagrange-loop-enter` behind `sudo`,
and the forced command on each key. Nothing yet makes that account.
Today the host roles create only service accounts and remove their
`authorized_keys` (`lagrange_host` role `accounts`); `sshd` is hardened
for the operator (`access`). Adding a teammate means hand edits on the
server: a user, a key, a group, a rights row, then explaining to the
person how to point their chat at the server. Removing one means
remembering every one of those. A hand-made account is also invisible
to the drift check, so a forgotten key stays.

## What Changes

- **`mix host.person add`** (`deployment/FR-238`):
  `mix host.person add NAME --key FILE --name FULL_NAME --email ADDRESS
  --tenants a,b [--approve a] [--shell]` validates the rows, writes the
  person row to the host repository's `lagrange_persons` and the rights
  rows to each tenant's `loop: persons:` in the format of
  `deployment/FR-244`, commits both files there (no push), converges the
  `persons` role and the `loop_access` tasks only, and prints the MCP
  setup lines for Claude Code, Cursor and Codex for each tenant. The key
  is installed with the key options `deployment/FR-244` gives, so it
  reaches only the wrapper unless the rows grant a shell.
- **`mix host.person remove NAME`** (`deployment/FR-239`) deletes the
  rows, the account, its keys and its rights, and ends its live
  sessions; the run events that name the person stay.
- **Drift names undeclared persons** (`deployment/FR-240`). The drift
  timer and `mix host.status` name every account in the persons group,
  every key and every rights-file entry that the rows do not declare;
  `mix host.person list` prints the rows.

## Non-Goals

- The rights rows' format, the rights file, the wrapper, the entry
  script, the sudoers lines, the key options and what a person may do
  inside a tenant's loop: `deployment/FR-244` and the rest of
  `know-who-drives-the-loop`. This change writes the rows it reads and
  installs keys with its options.
- Single sign-on, certificates or a key server. One public key file per
  add; a person with two machines runs `add` with `--key` twice (the
  second appends).
- Which capabilities a person owns: `give-each-capability-an-owner`
  keeps owners in the product.
- Pushing the host repository, or converging other roles.

## Assumptions

- The host repository is the one `host-owns-the-machine` defines, with
  `inventory/group_vars/all/tenants.yml`; person rows go beside it in
  `persons.yml`, and a tenant's rights rows stay in its `loop:` block
  there, as `deployment/FR-244` reads them.
- `--approve` writes `approve: true` on that tenant's rights row; without
  it a person drives the loop and answers its questions, as
  `coding-loop/FR-182` gives a driver.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-238` to `deployment/FR-240`.

## Impact

- `packages/lagrange_host`: `Mix.Tasks.Host.Person` (`add`, `remove`,
  `list`), `LagrangeHost.Persons` (row validation, the rights rows and
  the MCP lines), a `persons` role (accounts, group, key file, session
  end), a drift check in the `drift` role and a line in `host.status`.
- Host repositories: a new `inventory/group_vars/all/persons.yml`;
  rights rows in `tenants.yml`.

## Consumers

- The owner's team host: each teammate is one `add`. Cost: one command
  and one key file per person. Escape hatch: `remove`.
- RESHER, axonn and Reelsberry as tenants: none; a tenant does not see
  the rows.
