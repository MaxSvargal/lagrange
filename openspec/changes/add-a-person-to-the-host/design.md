## Context

`host-owns-the-machine` makes a host a repository: `ops/host.exs`, an
inventory with `lagrange_tenants`, and a generated `allocation.yml`
that `mix host.converge` refuses to run without. Its roles create
service accounts per tenant and remove their `authorized_keys`;
`harden-the-shared-host` confines each tenant in its own slices and
hardens `sshd`. A person on the host today is the operator, made by
hand. The team plan needs a person account per teammate that reaches
only the loop gate (`know-who-drives-the-loop` on `lane/team-loop`) and
whose rights the gate reads.

## Goals / Non-Goals

Goals: one command adds or removes a person end to end and tells them
how to connect; the result is declared in the host repository, so drift
can find what was not. Non-Goals are in the proposal.

## Decisions

### D1. The rows are declared in the host repository

The persons file sits beside `tenants.yml` and is converged like any
other row, so a person is reviewed, versioned and reproducible on a
rebuilt host. `add` commits the file so the declaration and the host
cannot part; it does not push, by the repository rule that a person
pushes.

### D2. A forced command and `restrict`, not a restricted shell

`restrict` turns off forwarding, agent, X11 and the pty, and `command=`
replaces whatever the client asked with the gate, which reads the
request from `SSH_ORIGINAL_COMMAND`. A restricted shell or `nologin`
leaves forwarding to the `sshd` settings and depends on the shell's own
escapes. The account keeps `/bin/sh` because `sshd` runs the forced
command through it. The key file is root-owned under
`/etc/ssh/authorized_keys/%u` so the person's process cannot add a key;
`AuthorizedKeysFile` in the `access` role's drop-in keeps the
operator's `.ssh/authorized_keys` and adds that path; a person's home
has no `.ssh`, and drift names one that appears (`deployment/FR-240`).

### D3. Converge one role

`add` and `remove` run `mix host.converge -- --tags persons` so adding a
teammate never restarts a tenant's release or touches its database.
The `persons` role reads the rows and the tenants and nothing else.

### D4. The setup lines are printed, not installed

The person's chat runs on their own machine, which the operator does
not control. The command prints the exact lines for Claude Code
(`claude mcp add`), Cursor (`~/.cursor/mcp.json`) and Codex
(`~/.codex/config.toml`, `[mcp_servers.NAME]`), one server per tenant,
each running `ssh -T NAME@HOST mcp TENANT`; the operator sends them.

### D5. Removal ends sessions first

The role runs `loginctl terminate-user` and kills the account's
processes before deleting the account, so an open MCP session does not
outlive the person's access. History is the tenant's run events, which
live in the tenant's state directory, not the person's home, so
deleting the home loses nothing the loop reads.

## Alternatives rejected

- **One shared Unix account with a key option per person**
  (`environment="PERSON=ana"`). The sibling identifies a person by the
  Unix account; one account would make every process indistinguishable
  to `ps`, slices and audit.
- **SSH certificates.** Better for a large team, but they need a CA key
  kept somewhere and a renewal path; a handful of people with keys in a
  declared file is enough now.

## Enforcement

- `deployment/FR-238/S2` runs against a container host in the package's
  host tests and asserts the shell and the forward are refused.
- `deployment/FR-240` makes a hand-made person or key drift on the
  existing drift timer, so it is reported daily.
- `LagrangeHost.Persons.validate/2` is the only writer of the rows.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `mix host.converge` and its `--` passthrough | Reused with `--tags persons`. |
| `LagrangeHost.Allocation` tenant rows | Reused to validate tenants. |
| `accounts` role | Not reused: it removes keys by design; persons need the opposite. Its account task's locked-password pattern is copied. |
| `access` role `sshd` drop-in | Extended with one `AuthorizedKeysFile` path. |
| `drift` role | Extended with one check. |
| `host.status` | Extended with one line. |

## Risks / Trade-offs

- A forced command trusts the gate to parse `SSH_ORIGINAL_COMMAND`
  safely; that parser is the sibling's and is the attack surface.
- Deleting the home loses any file a person left there; persons have
  no shell, so there should be none.
- `blast_radius: critical`: the change writes `sshd` configuration on a
  shared host; a mistake there locks the operator out. The `access`
  role keeps the operator's own key path first and the host tests
  assert the operator still connects.

## Migration Plan

New file, new role, new command; nothing exists to migrate. A host with
hand-made person accounts sees them as drift on the first run and the
operator either declares or removes them.

## Open Questions

- The rights file's path and format, and the gate's name, are the
  sibling's to decide; this draft proposes `/etc/lagrange/persons.tsv`
  and `/usr/local/bin/lagrange-loop-gate`.
