## Why

The owner's requirement of 2026-11-06: several projects are developed in
parallel on one Linux server, each in an endless loop, and several team
members connect over SSH, each with their own Unix account. Each person
works on specs from a local agent chat that drives the loop over MCP
(`coding-loop/FR-9`).

The loop cannot tell those people apart. `mix lagrange.loop mcp` runs as
whoever reached it, `log` records only `person` or `orchestrator`, and
that word is the caller's (`--by orchestrator`). An approval's `Person:`
trailer comes from the git configuration of the account the command runs
as, which on a shared server is the project's service account. Nothing
stops a member of one project from driving another project's loop, and
`on_wait` has one addressee for every change.
`keep-people-on-the-specs-and-agents-on-the-code` records this gap:
nothing in a command tells who gave it. This change closes it as far as
an SSH login can.

## What Changes

- **The SSH login is the identity** (`coding-loop/FR-180`). A person's
  Unix account reaches a project's loop only through a wrapper the host
  installs, which runs `mix lagrange.loop mcp` (or one subcommand) as the
  project's service account through `sudo` and passes the authenticated
  account name. No flag names a person. A loop with no persons file runs
  as today, with the person being the account that runs the command.
- **Every act names its person and its actor** (`coding-loop/FR-181`).
  `log` records the person and whether the act was the person's or their
  orchestrator's; an approval made through the loop names the person in
  its trailer and as its author.
- **The host repo says who may drive and who may approve**
  (`coding-loop/FR-182`). A tenant's `loop:` block lists the persons who
  may drive its loop and marks those who may approve as a person.
  Everyone else is refused by name; a driver who is no approver keeps
  every act an orchestrator may take.
- **`on_wait` reaches the person who owns the change**
  (`coding-loop/FR-183`): the person named in its metadata, else its
  approver, else every approver of the tenant. The input carries them
  as `owner` and lists `addressees`, which
  `give-each-capability-an-owner` extends with the capability owners,
  each person once. `inbox --mine` lists the items of one's own
  changes.
- **The host's converge writes the access** (`deployment/FR-244`): the
  wrapper, the sudoers lines and the persons file, from the host repo,
  and nothing in a person's home. It gives the key options that limit a
  person's key to the wrapper as a forced command; a shell is a
  separate, explicit grant in the person's rights row.

## Non-Goals

- Authentication other than SSH, or a web sign-in.
- Telling a person's keystroke from their own chat's call. Within one
  person, `--by orchestrator` stays the caller's word, guarded by the
  harness asking before each call that is not pre-approved.
- Telling a person from code running as the service account. A coder
  turn runs as that account today; `schedule-coder-turns-across-credentials`
  runs it under another account (design, D2).
- Per-person budgets or capacity. Capacity is
  `schedule-coder-turns-across-credentials`.
- Creating and removing persons' Unix accounts and installing their
  keys: `add-a-person-to-the-host` on `lane/team-scale`, which writes the
  rights rows in this change's format and installs each key with this
  change's key options.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-180` to `coding-loop/FR-183`.
- `deployment`: adds `deployment/FR-244`.

## Impact

- `packages/lagrange_loop`: the person reader and the persons file, the
  person and actor on every run event, `log --person`, the refusal of an
  unlisted person and of a driver who is no approver, the owner of a
  change and the `on_wait` input's person fields, `inbox --mine`, the
  `person:` the loop passes to `Gatehouse.OpenSpec.Approve.approve/3`;
  the host profile key `persons`.
- `packages/lagrange_host`: a tenant row's `loop:` block, the wrapper and
  enter script templates, the sudoers drop-in, the persons file, the
  key options and the `shell` grant.
- `packages/gatehouse_openspec`: the metadata key `owner:`.
- Two Spec Change Requests on `run-the-loop-the-same-on-every-host`: the
  key `persons` in `coding-loop/FR-140`'s closed list, and `person` as a
  host field in `coding-loop/FR-142`.

## Consumers

- RESHER: its team drives its loop on the shared server from their own
  chats. Cost: a `loop:` block in its tenant row and one MCP entry per
  person, `ssh ACCOUNT@server lagrange-loop resher`. Escape hatch: no
  persons file gives today's single-person loop.
- axonn, Reelsberry: tenants of the same kind of host
  (`host-owns-the-machine`). Cost: none until their rows gain a `loop:`
  block.
