## Why

The owner, 2026-11-24 (translated): "Harness accounts can be set up on any
of our machines and an agent can work on any remote machine too. It must
balance." The owner then answered the questions of the first drafts the same
day (see `## Decisions`): agents are not moved onto the check host 178; each
harness runs its workspaces locally, on its own host; 178 may get harnesses
of its own later. So this draft does not send a run's turns to another host.
It lets a harness, meaning a Claude account signed in on a host with the
loop's tools, live on any host of the fleet, runs every workspace of that
harness on that same host, and makes the accounts one fleet pool, because
one account can be signed in on several hosts and its rate limit is the
account's, not the host's.

What the platform has today is per host:

- **The account pool is a host's.** `lagrange_loop_claude_accounts` rows
  (`name`, `dir` or `user`, `turns`) are a host's inventory
  (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:12`,
  `packages/lagrange_host/lib/lagrange_host/loop_rows.ex:6`), the turn sum is
  per host (`lagrange@4c48c58f6:packages/lagrange_host/priv/ansible/roles/loop_host/tasks/turns.yml:8`),
  and a turn takes the account with the fewest running turns on that host
  (`openspec/changes/spread-turns-over-one-loops-accounts/proposal.md:8-10`).
  A rate limit is per account, but a limit hold is placed in the account's
  directory on one host
  (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:108-128`), so a
  second host would keep spending an account the first host found limited.
- **A sign-in loss holds the whole pool of one host.** On 2026-11-13 every
  turn on both accounts of 130 ended not signed in, and three loops ended
  failed (`openspec/changes/hold-a-loop-through-a-sign-in-loss/proposal.md:3-16`).
- **The turn limit is a host's** (`openspec/specs/loop-resources/spec.md:69-76`).
- **Only loop rows run agents.** A fleet row is `:loop` or `:check`
  (`packages/lagrange_host/lib/lagrange_host/fleet.ex:11`); a check host gets
  seats and mirrors only
  (`openspec/changes/archive/2026-12-29-describe-the-host-fleet-in-one-file/proposal.md:26-35`).
  Nothing lets a check host such as 178 carry a harness later, and nothing
  records which products a host may never hold: Axonn is not held on dev1
  (`openspec/changes/archive/2026-12-29-build-only-the-products-a-host-declares-in-the-canary/design.md:22`),
  a rule the owner now calls temporary and forced, with an exception for
  dev1's accounts.
- **Mirrors diverge.** 130's `/srv/git` forwards to 178 and 178 to 217
  (`openspec/changes/archive/2026-12-29-describe-the-host-fleet-in-one-file/proposal.md:9-14`),
  and pushes to 217 stranded
  (`openspec/changes/name-each-repositorys-mirror-once-and-end-empty-turns/proposal.md:14-16`).
  `deployment/FR-557` names each product's loop mirror; nothing makes the
  other copies fetch caches that a harness on another host reads from and
  never pushes to.

This change builds on `describe-the-host-fleet-in-one-file`
(`deployment/FR-478` to `deployment/FR-481`) and
`name-each-repositorys-mirror-once-and-end-empty-turns` (`deployment/FR-557`,
`coding-loop/FR-781`).

## Decisions

The owner's answers, 2026-11-24, to the questions of the first anyhost
drafts (translated):

1. "No, I will not move agents to 178, so leave it as it is: let them run
   their workspaces locally. 178 may get its own local harnesses later."
   Hence `coding-loop/FR-843`: a harness runs every workspace on its own
   host, and a future harness on 178 is one more harness host of
   `deployment/FR-587`, not a remote executor.
2. "'Locally' means a lane on the local harness; I will say myself when to
   start the remote loop." This draft starts no loop on any host; the
   fallback to a local lane is `move-a-run-between-hosts-at-a-turn-boundary`.
3. On keeping Axonn off hosts: "It is a temporary, forced decision; I may
   sometimes use dev1's tokens." Hence the `never:` list of
   `deployment/FR-587` stays a fleet rule a person edits, and an Axonn
   harness on another host may take an account that dev1 uses as an
   allowed exception the fleet file records, with every such turn recorded
   (`coding-loop/FR-841`).
4. The question of an account and slice, or containers, for agents on 178
   is moot after answer 1. The withdrawn draft
   `run-loop-turns-on-the-check-host-under-their-own-account` and its ids
   `deployment/FR-585`, `deployment/FR-586` and `coding-loop/FR-838` to
   `coding-loop/FR-840` are withdrawn and not reused (design.md,
   `## Withdrawn ids`).

Decided by the orchestrator, 2026-11-24, under the owner's rule "settle
best-practice choices yourself, never ask", on the three questions this
draft left to the person (the other two are in
`move-a-run-between-hosts-at-a-turn-boundary`):

5. **Accounts per host.** Pooling adds CPU, not model capacity, since the
   rate limit is the account's. So the fleet file lists today's two accounts
   of 130 only, and an account gains a host when that host's harness exists
   and a person has signed the account in there. The derive refuses an
   account listed on a host that has no harness row (`deployment/FR-587`,
   `coding-loop/FR-841`).
6. **The Axonn exception.** One named dev1 account, taken by Axonn's harness
   on another host for at most half of that account's `turns`, so dev1's
   own loops keep the rest. The `exceptions:` entry carries an end date
   (`until`); an expired entry is no entry (`coding-loop/FR-841/S3` and
   `S4`).
7. **Limit holds.** A limit hold applies on every host, with no reserved
   share for attended work on any host: a host that kept spending a
   limited account would only earn more refusals (`coding-loop/FR-841/S1`).

## What Changes

- **`deployment/FR-587`: any fleet row may carry a harness, and the fleet
  records what each host may never hold.** A row of any role takes
  `harness:` (the accounts signed in there, each with its `user` or `dir`,
  and the products whose runs it may take) and `never:` (products the host
  may not hold). `mix host.fleet hosts --json` prints per host its role,
  products, `never:`, harness accounts and the capabilities the last probe
  read (toolchain pins, Playwright, qpdf, Postgres connections left, cores,
  memory, disk). A product in a host's `never:` list is refused by the
  derive, by a clone on that host and by that host's harness.
- **`deployment/FR-588`: one canonical mirror per product, the others fetch
  caches.** The loop mirror of `deployment/FR-557` is the product's
  canonical mirror. Every other host's copy is refreshed by the canonical
  mirror's forward and is configured as a fetch cache: a clone on that host
  fetches from it and pushes to the canonical URL (`pushurl`).
- **`coding-loop/FR-841`: the Claude accounts are one fleet pool, with a
  recorded exception for a product that may borrow an account.** The fleet
  file lists `accounts:` (name, `turns`, home host) and each harness row
  where each is signed in. A person signs an account in once per host; the
  platform never copies or reads a credential. A limit hold is fleet wide:
  it is recorded in the canonical loop store and every host skips the
  account until it lifts. A sign-in loss is a hold on that account and host
  only. An `exceptions:` entry (product, account, `since`, `until`, person,
  reason) lets a product's harness on another host take an account whose
  home host lists that product in `never:`, for at most half the account's
  `turns` and only before `until`; every turn taken under it records the
  exception. An account is listed only on hosts whose harness row exists.
- **`coding-loop/FR-842`: an account's `turns` is a fleet count.** Before it
  takes an account, a harness counts the account's live turns over every
  harness host; the per-host limit of `coding-loop/FR-321` stays per host.
- **`coding-loop/FR-843`: a harness runs each workspace on its own host.** A
  run's worktree, agent turns and hooks are on the host of the harness that
  took the run, and the run row records that host. No step mounts a
  worktree from another host or sends a turn to another host. Gates keep
  their routing to check seats (`route-heavy-runs-to-every-check-host-of-the-fleet`).

## Non-Goals

- Running a run's turns on another host than its harness's (answer 1).
- Starting or moving a loop on another host: the person starts a remote loop
  (answer 2); the fallback of a slow server is phase 2,
  `move-a-run-between-hosts-at-a-turn-boundary`.
- Placing a new run by a score over hosts: a run goes to the harness that
  takes it. The score of the first draft is dropped with answer 1.
- Handling tokens: the person runs `claude /login` on each host.

## Capabilities

### Modified Capabilities

- `loop-host`: `deployment/FR-587`, `deployment/FR-588`.
- `loop-resources`: `coding-loop/FR-841`, `coding-loop/FR-842`.
- `coding-loop`: `coding-loop/FR-843`.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Fleet` (`harness:`, `accounts:`,
  `never:`, `exceptions:`, the host list), `mix host.fleet hosts`, the
  probe's capability rows, the `loop_host` role's clone configuration
  (`pushurl`) and its account rows derived from the fleet.
- `packages/lagrange_loop`: `Lagrange.Loop.Accounts` (fleet holds, fleet
  counts, the exception record), `Lagrange.Loop.LimitHold` (host-scoped
  sign-in holds), the run row (`harness_host`).

## Consumers

- Lagrange's loop and RESHER's loop on 130, whose accounts `packages/lagrange_loop/lib/lagrange/loop/accounts.ex` takes: an account limited on one host is skipped on every host, and a sign-in loss on one host leaves the others running.
  - Cost: fleet rows and one sign-in per account and host.
  - Escape hatch: with no `accounts:` in the fleet file each host keeps its own `lagrange_loop_claude_accounts`, as today.
- Axonn's harness on a host other than dev1: it may take one named dev1 account, for at most half its `turns` and until the entry's end date, while Axonn stays off dev1.
  - Cost: one `exceptions:` entry and a sign-in of that account on Axonn's host.
  - Escape hatch: removing the entry, or its end date passing, ends the borrowing at the next take.
