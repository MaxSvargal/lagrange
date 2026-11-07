## Context

`host-owns-the-machine` makes a host a repository: `ops/host.exs`, an
inventory with `lagrange_tenants`, and a generated `allocation.yml`
that `mix host.converge` refuses to run without. Its roles create
service accounts per tenant and remove their `authorized_keys`;
`harden-the-shared-host` confines each tenant in its own slices and
hardens `sshd`. A person on the host today is the operator, made by
hand. `know-who-drives-the-loop` (on `lane/team-loop`) identifies a
person by the Unix account and, in `deployment/FR-244`, writes each
tenant's rights file, wrapper, entry script and sudoers lines from the
rights rows in the tenant's `loop:` block, and gives the key options
that limit a person's key to the wrapper. This change makes and removes
the account those rows name.

## Goals / Non-Goals

Goals: one command adds or removes a person end to end and tells them
how to connect; the result is declared in the host repository, so drift
can find what was not. Non-Goals are in the proposal.

## Decided

- **A person's key reaches only the wrapper by default.** Decided
  2026-11-06 by the orchestrator: `add` installs each key with
  `restrict` and the forced command of `deployment/FR-244`, and a shell
  is the explicit `--shell` grant, written as `shell: true` in the
  person's rights rows. Reason: least privilege; a loop operator does
  not need a shell.

## Decisions

### D1. The rows are declared in the host repository

A person is two kinds of row. The person row in `persons.yml`
(`lagrange_persons`) holds the account and its keys: what this change
owns. The rights rows in each tenant's `loop: persons:` in
`tenants.yml` hold `account`, `name`, `email`, `approve` and `shell`,
in the format `deployment/FR-244` reads and renders into
`/etc/lagrange/loop/<tenant>/persons.json`. `add` writes both and
validates them with the checks `deployment/FR-244` runs (an absent
approver, `shell` that disagrees across an account's rows), so the
converge never refuses what `add` wrote. It commits both files so the
declaration and the host cannot part; it does not push, by the
repository rule that a person pushes.

### D2. A root-owned key file with the options of `deployment/FR-244`

The key options, the forced command and the wrapper's parsing of
`SSH_ORIGINAL_COMMAND` are `deployment/FR-244`'s. This change installs
the keys: the key file is root-owned under `/etc/ssh/authorized_keys/%u`
so the person's process cannot add a key; `AuthorizedKeysFile` in the
`access` role's drop-in keeps the operator's `.ssh/authorized_keys` and
adds that path; a person's home has no `.ssh`, and drift names one that
appears (`deployment/FR-240`). The account keeps `/bin/sh` because
`sshd` runs the forced command through it, and because a `--shell`
grant needs it.

### D3. Converge two parts, in order

`add` runs `mix host.converge -- --tags persons` and then
`mix host.converge -- --tags loop_access`, so adding a teammate never
restarts a tenant's release or touches its database. The account must
exist before `deployment/FR-244` renders rights for it, because that
converge refuses an account absent on the machine. Between the two
runs the key reaches the wrapper, which refuses the account by name.
`remove` runs them in the opposite order: rights first, then the
account. The `persons` role reads the person rows, the rights rows'
`shell` and the tenants, and nothing else.

### D4. The setup lines are printed, not installed

The person's chat runs on their own machine, which the operator does
not control. The command prints the exact lines for Claude Code
(`claude mcp add`), Cursor (`~/.cursor/mcp.json`) and Codex
(`~/.codex/config.toml`, `[mcp_servers.NAME]`), one server per tenant,
each running `ssh -T NAME@HOST lagrange-loop TENANT`, the entry
`know-who-drives-the-loop` gives; the operator sends them.

### D5. Removal ends sessions first

The role runs `loginctl terminate-user` and kills the account's
processes before deleting the account, so an open MCP session does not
outlive the person's access. History is the tenant's run events, which
live in the tenant's state directory, not the person's home, so
deleting the home loses nothing the loop reads.

## Alternatives rejected

- **One shared Unix account with a key option per person**
  (`environment="PERSON=ana"`). `know-who-drives-the-loop` identifies a
  person by the Unix account; one account would make every process
  indistinguishable to `ps`, slices and audit.
- **SSH certificates.** Better for a large team, but they need a CA key
  kept somewhere and a renewal path; a handful of people with keys in a
  declared file is enough now.
- **A person's rights in `persons.yml`.** One source per fact:
  `deployment/FR-244` already reads them from the tenant's `loop:`
  block, so this change writes them there.

## Enforcement

- `deployment/FR-238/S2` runs against a container host in the package's
  host tests and asserts the shell and the forward are refused.
- `deployment/FR-240` makes a hand-made person, key or rights entry
  drift on the existing drift timer, so it is reported daily. It also
  reports a product's capability owner whose email has no rights row on
  the host (`coding-loop/FR-175`), read from the tenant's own `status`,
  so the drift check never reads a product's repository itself.
- `LagrangeHost.Persons.validate/2` is the only writer of the person
  rows and of the rights rows `add` and `remove` touch.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `mix host.converge` and its `--` passthrough | Reused with `--tags persons` and `--tags loop_access`. |
| `LagrangeHost.Allocation` tenant rows | Reused to validate tenants. |
| The checks and key options of `deployment/FR-244` | Reused; `add` validates with them and installs keys with them. |
| `accounts` role | Not reused: it removes keys by design; persons need the opposite. Its account task's locked-password pattern is copied. |
| `access` role `sshd` drop-in | Extended with one `AuthorizedKeysFile` path. |
| `drift` role | Extended with one check. |
| `host.status` | Extended with one line. |

## Risks / Trade-offs

- A forced command trusts the wrapper to parse `SSH_ORIGINAL_COMMAND`
  safely; that parser is `deployment/FR-244`'s and is the attack
  surface.
- Deleting the home loses any file a person left there; without a shell
  grant there should be none.
- `blast_radius: critical`: the change writes `sshd` configuration on a
  shared host; a mistake there locks the operator out. The `access`
  role keeps the operator's own key path first and the host tests
  assert the operator still connects.

## Migration Plan

New file, new role, new command; nothing exists to migrate. A host with
hand-made person accounts sees them as drift on the first run and the
operator either declares or removes them.

## Open Questions

None. The rights file, wrapper and key options are
`know-who-drives-the-loop`'s names, and the key restriction is decided
above.
