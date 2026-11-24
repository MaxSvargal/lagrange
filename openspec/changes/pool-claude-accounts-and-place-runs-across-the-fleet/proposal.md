## Why

The owner, 2026-11-24 (translated): "Harness accounts can be set up on any
of our machines and an agent can work on any remote machine too. It must
balance." Phase 1 (`run-loop-turns-on-the-check-host-under-their-own-account`)
lets a person send a product's runs to one named host. This phase 2 draft
makes the choice automatic and makes the Claude accounts one fleet pool.

What the platform has today is per host:

- **The account pool is a host's.** `lagrange_loop_claude_accounts` rows
  (`name`, `dir` or `user`, `turns`) are a host's inventory
  (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:12`,
  `packages/lagrange_host/lib/lagrange_host/loop_rows.ex:6`), the turn sum is
  per host (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/turns.yml:8`),
  and a turn takes the account with the fewest running turns on that host
  (`openspec/changes/spread-turns-over-one-loops-accounts/proposal.md:8-10`).
  A rate limit is per account, not per host, but a limit hold is placed in
  the account's directory on one host
  (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:108-128`), so a
  second host would keep spending an account the first host found limited.
- **A sign-in loss holds the whole pool of one host.** On 2026-11-13 every
  turn on both accounts of 130 ended not signed in, and three loops ended
  failed (`openspec/changes/hold-a-loop-through-a-sign-in-loss/proposal.md:3-16`).
- **The turn limit is a host's** (`openspec/specs/loop-resources/spec.md:69-76`).
- **Hosts have no capabilities.** A fleet row names a role and products
  (`packages/lagrange_host/lib/lagrange_host/fleet.ex:11`). Nothing says which
  host has Playwright, qpdf, the product's toolchain pin, a Postgres budget,
  or which products a host may never hold: Axonn is not held on dev1
  (`openspec/changes/build-only-the-products-a-host-declares-in-the-canary/design.md:22`).
- **Load is read in three ways.** The gate route compares load per core
  against `GATEHOUSE_LOAD_PER_CPU` (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:128-132`),
  the lane gate against an idle-core floor
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:672-684`),
  and the loop's turn admission against `load_per_core` 2.0
  (`openspec/changes/admit-coders-and-agents-by-measured-load/proposal.md:7-16`).
- **Mirrors diverge.** 130's `/srv/git` forwards to 178 and 178 to 217
  (`openspec/changes/describe-the-host-fleet-in-one-file/proposal.md:9-14`),
  and pushes to 217 stranded
  (`openspec/changes/name-each-repositorys-mirror-once-and-end-empty-turns/proposal.md:14-16`).
  `deployment/FR-557` names each product's loop mirror; nothing makes the
  other copies fetch caches that a remote worktree reads from and never
  pushes to.

## What Changes

- **`deployment/FR-587`: the fleet is a host registry with capabilities and
  placement rules.** `mix host.fleet hosts --json` prints, per host, the
  role, the products it holds, `never:` products, and the capabilities the
  last probe read (toolchain pins, Playwright, qpdf, the Postgres connection
  budget left, cores, memory, disk). A product in a host's `never:` list is
  refused by the derive, by a clone on that host and by placement.
- **`deployment/FR-588`: one canonical mirror per product, the others fetch
  caches.** The loop mirror of `deployment/FR-557` is the product's
  canonical mirror. Every other host's copy is refreshed by the canonical
  mirror's forward and is configured as a fetch cache: a clone on that host
  fetches from it and pushes to the canonical URL (`pushurl`).
- **`coding-loop/FR-841`: the Claude accounts are one fleet pool.** The
  fleet file lists `accounts:` (name, `turns`) and, per host, where each is
  signed in (`user` or `dir`). A person signs an account in once per host;
  the platform never copies or reads a credential. A limit hold is fleet
  wide: it is recorded in the canonical loop store and every host skips the
  account until it lifts. A sign-in loss is a hold on that account and host
  only.
- **`coding-loop/FR-842`: an account's `turns` is a fleet count.** The
  dispatcher counts an account's live turns over every host it runs turns on
  before it takes the account; the per-host limit of `coding-loop/FR-321`
  stays per host.
- **`coding-loop/FR-843`: a run is placed by a score with hysteresis.** For a
  new run the watch filters hosts by product, rules, capabilities, disk
  above the floor, a free signed-in account and the host's admission, then
  takes the host with the lowest projected load per core, preferring the
  loop host within a margin of 0.25 per core and a host with a warm slot of
  the run's lock key within the same margin.

## Non-Goals

- Moving a running run between hosts: phase 3,
  `move-a-run-between-hosts-at-a-turn-boundary`.
- Two dispatchers for one product: the loop of `deployment/FR-557` stays one.
- Handling tokens: the person runs `claude /login` on each host.
- A weighted score with many terms: design D2 keeps one figure plus
  filters until a measurement says otherwise.

## Open questions for the person

1. **Concurrent use of one account on several machines.** Pooling adds CPU,
   not model capacity: the per-account rate limit is shared. Which accounts
   may be signed in on which hosts, and is concurrent use within their
   terms?
2. **Placement rules beyond Axonn.** Axonn is never on dev1. Are there more:
   RESHER only on hosts in one jurisdiction, Reelsberry only on 217, no
   product data (staging databases, dumps) on a check host?
3. **Who may hold the canonical mirror.** 130 holds both loops' mirrors and
   is at 99% disk. Should the canonical mirror of a product move to the host
   with the most disk, and with it the loop?
4. **Rate-limit holds and cost.** A fleet-wide hold stops an account on every
   host at once. Is that the wanted behaviour, or should one host keep a
   reserved share of each account for attended work?

## Capabilities

### Modified Capabilities

- `loop-host`: `deployment/FR-587`, `deployment/FR-588`.
- `loop-resources`: `coding-loop/FR-841`, `coding-loop/FR-842`.
- `coding-loop`: `coding-loop/FR-843`.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Fleet` (`accounts:`, `never:`, the
  registry), `mix host.fleet hosts`, the probe's capability rows, the
  `loop_host` role's clone configuration (`pushurl`).
- `packages/lagrange_loop`: `Lagrange.Loop.Accounts` (fleet holds and
  counts), `Lagrange.Loop.LimitHold` (host-scoped sign-in holds), a new
  placement module beside `Lagrange.Loop.Gate.Route`.

## Consumers

- Lagrange's loop and RESHER's loop on 130, whose accounts `packages/lagrange_loop/lib/lagrange/loop/accounts.ex` takes: runs are placed over 130 and 178 (and 217 when it holds the product).
  - Cost: fleet rows and sign-ins.
  - Escape hatch: a fleet with no `agents:` host places every run locally.
- An operator with a second product host (217): the same accounts serve it.
  - Cost: one sign-in per account there.
  - Escape hatch: with no `accounts:` in the fleet file each host keeps its own `lagrange_loop_claude_accounts`.
