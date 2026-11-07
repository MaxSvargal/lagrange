## Why

With several people on one host, each needs to know once a day what
their loops did and what waits on them, without reading `status` in
every tenant. The loop already has most of the parts, built for one
person:

- `coding-loop/FR-024` (`read-a-loops-sessions-and-report`) prints a
  report across runs for a period: tasks converged and parked, repairs,
  reviewer rounds, denials, tokens and cost per converged task, changes
  archived. It is pulled by hand, for everyone's work at once, and does
  not list what waits.
- `coding-loop/FR-037` lists what waits and on whom, now.
- `coding-loop/FR-025` builds a digest of the inbox once per base commit,
  only when nothing can start, and pushes it through `on_wait` to the
  one person and the orchestrator.
- `verification/FR-1065` lists a person's decisions from the
  repository.

What is missing is the person: one message for one named person, of the
items theirs (`coding-loop/FR-175`), the changes that landed with what
each cost and the holds that stopped their loops, across every tenant
they work in, sent on a schedule and not only when a loop idles. People
work across projects and want one message, not one per project.

## What Changes

- **A person's section of one tenant** (`coding-loop/FR-178`):
  `mix lagrange.loop digest --person NAME [--since TIME] [--json]` and
  its MCP tool print, from run events and the repository, the items
  waiting on that person with their age, the changes landed and parked
  in the period with spend per landed change, the holds in force with
  their durations, and the week's spend against its pace.
- **A sent digest ends its period** (`coding-loop/FR-179`):
  `digest --person NAME --sent UNTIL` records the send as a run event,
  and the next section starts there.
- **One digest a day per person, across the host's tenants**
  (`deployment/FR-246`): with `lagrange_digest: {at:, command:}` in the
  host repository, the host builds, once a day, one message per person
  listed in any tenant's rights file (`deployment/FR-244`), with a
  section per tenant that lists them, each built by that tenant's own
  loop account, and runs the command once with it; empty sections are
  left out and an empty message is not sent.

## Non-Goals

- Mail, chat or any delivery channel. The host's `command` is a
  command, like `on_wait`; the team decides where it goes.
- New figures. Every number is one `coding-loop/FR-024`, `FR-034`,
  `FR-062` or `FR-172` already computes.
- A model summarising the day. The digest is assembled, not written.
- Reading one tenant's run events from outside it. Each section is
  built by its tenant's loop account; the host only puts sections
  together.
- A scheduled digest on a machine with no host repository. `digest`
  answers by hand there.

## Assumptions

- A person is named as `give-each-capability-an-owner` names one, and
  their items are those `coding-loop/FR-175` gives them. On a host that
  name is the account of the rights file (`know-who-drives-the-loop`).
- The host's local time zone is the team's; `at:` is read in it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-178` and `coding-loop/FR-179`.
- `deployment`: adds `deployment/FR-246`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Digest` (assembly), a
  `digest` subcommand with `--person`, `--since`, `--json` and `--sent`,
  and its MCP tool.
- `packages/lagrange_host`: the host repository key `lagrange_digest`,
  a `digest` role with its timer, service and collector script, and the
  unprivileged account the command runs as.

## Consumers

- The owner's team: each person's morning summary, one message across
  the tenants they work in. Cost: a `lagrange_digest` block in the host
  repository and one command. Escape hatch: no block sends nothing;
  `digest` still answers.
- RESHER, axonn, Reelsberry: none; a tenant's loop only builds its
  section when asked.
