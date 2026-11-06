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

What is missing is the person: a digest for one named person, of the
items theirs (`coding-loop/FR-175`), the changes that landed with what
each cost, the holds that stopped their loop, sent on a schedule and
not only when the loop idles.

## What Changes

- **A digest per person** (`coding-loop/FR-178`):
  `mix lagrange.loop digest --person NAME [--since TIME] [--json]` and
  its MCP tool print, from run events and the repository, the items
  waiting on that person with their age, the changes landed and parked
  in the period with cost per landed change, the holds in force with
  their durations, and the week's spend against its pace.
- **Sent once a day** (`coding-loop/FR-179`): with
  `loop: [digest: [at:, persons:]]` the watch builds each listed
  person's digest once a day and runs the `on_digest` command with it;
  an empty digest is not sent.

## Non-Goals

- A digest across tenants. Each tenant's loop builds its own; a person
  with three tenants gets three (open question in the design).
- Mail, chat or any delivery channel. `on_digest` is a command, like
  `on_wait`; the product decides where it goes.
- New figures. Every number is one `coding-loop/FR-024`, `FR-034`,
  `FR-062` or `FR-172` already computes.
- A model summarising the day. The digest is assembled, not written.

## Assumptions

- A person is named as `give-each-capability-an-owner` names one, and
  their items are those `coding-loop/FR-175` gives them.
- The host's local time zone is the team's; `at:` is read in it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-178` and `coding-loop/FR-179`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Digest` (assembly), a
  `digest` subcommand and MCP tool, the watch's daily step, `loop:` key
  `digest: [at:, persons:]` and `on_digest:`.

## Consumers

- The owner's team: each person's morning summary from each tenant.
  Cost: a `digest:` block and an `on_digest` command. Escape hatch: no
  `digest:` block sends nothing; the command still answers.
- RESHER, axonn, Reelsberry: none until they set the block.
