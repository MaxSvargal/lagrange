## Context

The loop reports in three ways today: `status` (now, one tenant),
`report` (a period, every run, `coding-loop/FR-024`) and the idle
digest (`coding-loop/FR-025`, the inbox once per base commit when
nothing can start). All three assume one person. A team host has
several people and several tenants: `give-each-capability-an-owner`
gives each item its capability owners (`coding-loop/FR-175`), and
`know-who-drives-the-loop` (on `lane/team-loop`) lists each tenant's
persons in its rights file `/etc/lagrange/loop/<tenant>/persons.json`
and reaches its loop through `lagrange-loop-enter` (`deployment/FR-244`).
This change puts the existing figures in front of each person once a
day, in one message.

## Goals / Non-Goals

Goals: one command that tells a named person what waits on them and
what one tenant's loop did since they last heard, and one scheduled
message per person that puts every tenant's section together.
Non-Goals are in the proposal.

## Decided

- **One digest per person across the host's tenants.** Decided
  2026-11-06 by the orchestrator: each person gets one message a day
  with a section per tenant, replacing this draft's earlier per-tenant
  default (D5). Reason: people work across projects and want one
  message.

## Decisions

### D1. Assembled from existing computations

`Lagrange.Loop.Digest.build/3` calls the functions behind `report`
(`coding-loop/FR-024`), the metrics rollup (`coding-loop/FR-069`), the
pace (`coding-loop/FR-062`), the inbox filter (`coding-loop/FR-175`)
and the person queue (`verification/FR-1065`), and adds nothing but the
selection by person and period. So a digest number can never disagree
with `report` for the same period (`coding-loop/FR-178/S2`). Spend is
in weighted tokens, with dollars beside for `api` spend, the unit of
`coding-loop/FR-172`.

### D2. The period runs from the last digest sent

A fixed 24 hours would drop what happened while a send failed or the
loop was down, and repeat what a person already read after a manual
`--since`. A section's period starts where the last sent one ended,
read from the tenant's run events (`coding-loop/FR-179`), so every
event is in exactly one sent digest.

### D3. A command, like `on_wait`

Where a digest goes (mail, a chat channel, a file) differs per team.
The host's `command` takes JSON on standard input as `on_wait` does
(`coding-loop/FR-010`), so a team reuses the script it already has.

### D4. Empty digests are not sent

A daily message that says nothing teaches people to ignore it. An empty
section is left out and does not end its period, so the next sent one
covers the quiet days too; a message with no section is not sent.

### D5. The host puts sections together; each tenant builds its own

```yaml
# group_vars/all/digest.yml in the host repo
lagrange_digest:
  at: "09:00"
  command: /usr/local/bin/team-digest-send
```

The host's converge writes a timer for `at` and a collector,
`/usr/local/libexec/lagrange-digest`, that runs as root. For each
account listed in any tenant's rights file, in tenant order, it runs
`lagrange-loop-enter TENANT ACCOUNT digest --person ACCOUNT --json` as
that tenant's loop account (`runuser`), for each tenant that lists the
account. It never reads a tenant's run events or database itself, so
the tenant boundary holds: the one process that sees several tenants'
output sees only sections the person may read in each tenant anyway.
It runs `command` once per person, as the unprivileged account
`lagrange-digest`, with the person's account, name and email from the
rights file and the non-empty sections. When the command exits 0 it
runs `digest --person ACCOUNT --sent UNTIL` in each tenant whose
section went out. A tenant whose section cannot be built (its loop
down) appears as a section naming the failure and is not marked sent.

The timer fires at `at` and then every 15 minutes three more times.
Each run sends only persons not yet sent that day, from a state file
under `/var/lib/lagrange/digest/`, so a restart does not repeat a
message and a failed command is tried at most three more times.

## Alternatives rejected

- **Extend `coding-loop/FR-025`.** It is an idle signal for the
  orchestrator, triggered by the queue, not the clock; making it
  per-person and daily would change when the orchestrator hears.
- **One digest per tenant, sent by each tenant's watch.** Rejected
  (Decided above): a person on three tenants gets three messages.
- **A host reader of every tenant's run events.** One process with
  every tenant's database credentials crosses the boundary the host
  keeps; D5 asks each tenant for its section instead.

## Enforcement

- `coding-loop/FR-178/S2` compares the digest with `report` over the
  same events.
- The sent marker is a run event in each tenant (`coding-loop/FR-179`);
  the day's sends are the collector's state file
  (`deployment/FR-246/S2`).
- `deployment/FR-246/S1` asserts each section was built by its
  tenant's loop account.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `report` computation (`coding-loop/FR-024`) | Reused for landed and parked changes and their spend. |
| Metrics rollup (`coding-loop/FR-069`) and pace (`coding-loop/FR-062`) | Reused. |
| `inbox --for person NAME` (`coding-loop/FR-175`) | Reused for the items. |
| `PersonQueue --person` (`verification/FR-1065`, `verification/FR-1137`) | Reused for the repository's items. |
| `on_wait` invocation (`coding-loop/FR-010`) | Reused for the host's `command`. |
| Rights file and `lagrange-loop-enter` (`deployment/FR-244`) | Reused for the recipients and to reach each tenant's loop. |
| Idle digest (`coding-loop/FR-025`) | Unchanged. |

## Risks / Trade-offs

- The collector runs as root to switch to each tenant's account. It
  runs only the entry script with a fixed subcommand and hands the
  command nothing but the sections.
- Time zone: one per host. A team across zones sets `at:` for the
  earliest riser.
- A tenant whose loop is down delays only its own section; the others
  still go out.

## Migration Plan

No host sets `lagrange_digest` today; the command works without it.

## Open Questions

None. The per-person, cross-tenant digest is decided above.
