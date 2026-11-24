## Context

Phase 2 of three. Phase 1 (`run-loop-turns-on-the-check-host-under-their-own-account`)
runs a product's turns, worktree and gates on one named remote host, with the
loop host the only dispatcher. This phase makes the host a choice and the
Claude accounts one pool. Phase 3 moves running runs.

## Evidence

MEASURED 2026-11-24 (the full readings are in the phase 1 design's
`## Evidence`): 130 at load 73.43 on 16 cores with 4.0 GB of 296 GB free;
178 at load 1.91 at 13:54 and refusing gates at load 52.56 to 78.92 earlier
the same day; RTT 41.1 ms; a new SSH connection 0.80 to 0.97 s. Of 68 loop
gate logs from 08:42 to 13:55 MSK, 39 ran on 178, 16 fell back after 178
refused, 12 were kept local and 1 had no route.

What exists, cited:

- Accounts: the host pool and its rows,
  `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:12`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:14`,
  `packages/lagrange_host/lib/lagrange_host/loop_rows.ex:48`; the turn sum,
  `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/turns.yml:8`;
  the take and its signed-out hold,
  `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:108-128`; the
  2026-11-13 sign-in loss,
  `openspec/changes/hold-a-loop-through-a-sign-in-loss/proposal.md:3-16`.
- The orchestrator's view of several loop hosts, approved and unbuilt:
  `openspec/changes/connect-the-orchestrator-to-its-loop-hosts/proposal.md:3-18`.
- The route already compares hosts by load per core and free cores
  (`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:59-69`).
- Mirrors: forward chain,
  `openspec/changes/describe-the-host-fleet-in-one-file/proposal.md:9-14`;
  the loop mirror per product and the refusal of work pushes elsewhere,
  `openspec/changes/name-each-repositorys-mirror-once-and-end-empty-turns/proposal.md:32-40`;
  the estate's drift of remotes and pins,
  `openspec/changes/declare-the-estate-and-check-every-connection/proposal.md:19-31`.
- Placement precedent: sandboxes go to the remote gateway with the most free
  memory and to the local one only when no remote one has room
  (`openspec/changes/place-sandboxes-on-a-remote-gateway-first/proposal.md:19-23`).
- Products a host may not hold: Axonn on dev1,
  `openspec/changes/build-only-the-products-a-host-declares-in-the-canary/design.md:22`.

## Decisions

### D1. Placement inputs: a host registry from the fleet

Options: (a) a new registry service; (b) the fleet file plus the probe's last
readings (recommended); (c) the estate file of
`declare-the-estate-and-check-every-connection`. Recommendation: (b). The
fleet file already lists every host, its role and products and is what the
converge reads. Static facts stay in the row (`never:`, `agents:`); measured
facts (toolchain pins, Playwright, qpdf, Postgres connections left, cores,
memory, disk) come from `mix host.probe`, which already reads a host over
SSH. Live load is read at placement time, by one multiplexed SSH call per
host, at most once per watch tick.

Hard filters, in order, each naming itself when it removes a host: the
product is held and not in `never:`; the RESHER off-limits directories are
not in the product's mirror (checked once per mirror update); the
capabilities the product's `loop:` settings require; disk above the
readiness floor plus the product's measured worktree size; an account of the
pool signed in on that host and not held; the host's own admission
(`deployment/FR-586` on a check host, `coding-loop/FR-412` on a loop host).

### D2. The score and hysteresis

Options:

- **A. One figure (recommended).** Projected load per core: the
  five-minute load plus one run's measured cores, over the host's cores.
  Ties within 0.25 per core go to the host with a warm slot of the run's
  lock key, then to the loop host. Testable, explainable in one log line,
  and the same reading the gate route already prints.
- **B. A weighted sum** of load, CPU PSI `some avg60`, disk share, free
  database connections and free gate seats. Each term is a filter in A
  already; weights would need a measurement nobody has.
- **C. Lowest measured turn wall time per host.** Needs history per host
  that does not exist yet; phase 3 records it, so C can replace A later.

Hysteresis applies to new runs in this phase: a host refused or found over
its ceiling is skipped for 10 min (three watch ticks) even if a later
reading is lower, so a host that swings (178 went from 78.92 to 1.91 within
hours) does not take and refuse runs in turn. Moves of running runs and their
dwell time are phase 3.

### D3. Accounts: a fleet pool with per-host sign-in

- An account is a Claude login; its rate limit is per account. The fleet
  file lists `accounts:` with `name` and `turns`; each host row lists where
  each account is signed in there (`user:` or `dir:`), as
  `lagrange_loop_claude_accounts` does on one host today. The converge
  derives each host's `lagrange_loop_claude_accounts` from it.
- A person signs each account in once per host (`claude /login` as that
  user or with that `CLAUDE_CONFIG_DIR`). The platform reads only
  `claude auth status`; it never copies, reads or moves a credential file,
  and never sets a token.
- **Turn limit.** `turns` becomes a fleet count: the dispatcher counts the
  account's live turns over every host before it takes it. One dispatcher
  per product starts all of that product's turns, so its own count is
  exact; for an account shared by two products' dispatchers, each reads the
  other's live count per account (`mix lagrange.loop accounts --json` over
  SSH, at most 60 s old) and a stale read counts as `turns` (full). The
  per-host limit of `coding-loop/FR-321` stays per host.
- **Rate-limit hold.** A limit refusal on any host places the hold in the
  canonical loop store with its `until`; every host's take skips the account
  until then.
- **Sign-in expiry on one host.** A not-signed-in stream on host H places a
  hold on (account, H) only, the probe row of H names the command a person
  runs there, and placement drops H for runs that need that account; the
  account keeps running on other hosts. With no account left on any host,
  the run waits, as `hold-a-loop-through-a-sign-in-loss` decided for one host.

### D4. One canonical mirror per product

Options: (a) every host's mirror is writable and forwards (today); (b) one
canonical mirror per product, the others fetch caches (recommended); (c) no
mirror on executor hosts, every fetch over the link. Recommendation: (b). The
canonical mirror is the loop mirror of `deployment/FR-557`. A cache is
refreshed by the canonical mirror's `post-receive` forward, which exists,
and refuses work pushes (`coding-loop/FR-781`). A worktree on any host
fetches from its host's cache (local disk, no link) and has `pushurl` set to
the canonical URL. A fetch that finds the cache behind a ref the runner
expects fetches that ref from the canonical mirror directly. (c) costs a
link transfer per worktree.

## Risks / Trade-offs

- [Two dispatchers read each other's counts] → a stale read counts as full,
  so the error is fewer turns, never more.
- [A fleet-wide hold idles an account everywhere] → open question 4.
- [Probe facts age] → placement uses them only as filters; a run that fails
  on a missing tool parks with the tool named, and the host's row is marked
  until the next probe.

## Migration Plan

Hosts with no `accounts:` in the fleet keep their own
`lagrange_loop_claude_accounts`. The first converge with `accounts:` writes
the same rows; turns run as before until a second host holds the account.
