## Why

A team host serves several people, each driving their projects' loops
from their own chat over MCP through SSH (`coding-loop/FR-009`, design
of `drive-a-loop-from-a-chat-within-limits`). The sibling draft
`know-who-drives-the-loop` (on `lane/team-loop`) says a person is the
SSH Unix account they arrive as and what each person may do per tenant.
Nothing yet makes that account. Today the host roles create only
service accounts and remove their `authorized_keys`
(`lagrange_host` role `accounts`); `sshd` is hardened for the operator
(`access`). Adding a teammate means hand edits on the server: a user, a
key, a group, a rights row, then explaining to the person how to point
their chat at the server. Removing one means remembering every one of
those. A hand-made account is also invisible to the drift check, so a
forgotten key stays.

## What Changes

- **`mix host.person add`** (`deployment/FR-238`):
  `mix host.person add NAME --key FILE --tenants a,b [--approve a]`
  validates the row, writes it to the host repository's
  `lagrange_persons`, commits it there (no push), converges the persons
  role only, and prints the MCP setup lines for Claude Code, Cursor and
  Codex for each tenant. The account can run only the loop gate: its key
  is `restrict`ed to a forced command.
- **`mix host.person remove NAME`** (`deployment/FR-239`) deletes the
  row, the account, its keys and its rights, and ends its live sessions;
  the run events that name the person stay.
- **Drift names undeclared persons** (`deployment/FR-240`). The drift
  timer and `mix host.status` name every account in the persons group,
  and every key, that the rows do not declare; `mix host.person list`
  prints the rows.

## Non-Goals

- What a person may do inside a tenant's loop, how the gate checks it,
  and the per-person run event fields: `know-who-drives-the-loop`. This
  change writes the rows it reads.
- Interactive shells for persons. A person who needs a shell is an
  operator, made by hand as today.
- Single sign-on, certificates or a key server. One public key file per
  add; a person with two machines runs `add` with `--key` twice (the
  second appends).
- Which capabilities a person owns: `give-each-capability-an-owner`
  keeps owners in the product.
- Pushing the host repository, or converging other roles.

## Assumptions

- `know-who-drives-the-loop` reads a person's rights from a root-owned
  file on the host and identifies the person by the Unix account; this
  draft writes `/etc/lagrange/persons.tsv` (name, tenant, right) and
  names its forced command `/usr/local/bin/lagrange-loop-gate`. Both
  names follow the sibling when it lands (open question).
- The host repository is the one `host-owns-the-machine` defines, with
  `inventory/group_vars/all/tenants.yml`; persons go beside it in
  `persons.yml`.
- `--approve` is the right to approve changes for that tenant
  (`verification/FR-1008`) through the gate; without it a person drives
  the loop and answers its questions.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-238` to `deployment/FR-240`.

## Impact

- `packages/lagrange_host`: `Mix.Tasks.Host.Person` (`add`, `remove`,
  `list`), `LagrangeHost.Persons` (row validation and the MCP lines), a
  `persons` role (accounts, group, keys, rights file, session end), a
  drift check in the `drift` role and a line in `host.status`.
- Host repositories: a new `inventory/group_vars/all/persons.yml`.

## Consumers

- The owner's team host: each teammate is one `add`. Cost: one command
  and one key file per person. Escape hatch: `remove`.
- RESHER, axonn and Reelsberry as tenants: none; a tenant does not see
  the rows.
