## Context

Phase 1 of two. The first series had three drafts: run turns on the check
host 178, pool the accounts and place runs, move runs between hosts. The
owner's answers of 2026-11-24 (proposal, `## Decisions`) withdrew the
first: agents are not moved to 178, and each harness runs its workspaces on
its own host. This draft keeps what still holds of the second: the fleet
says which hosts carry a harness and which products a host may never hold,
the Claude accounts are one pool over every harness host, and each product
has one canonical mirror. Phase 2
(`move-a-run-between-hosts-at-a-turn-boundary`) hands a run from a slow
server to a lane on the local harness.

## Evidence

MEASURED 2026-11-24, read-only, as dev2 on 130.17.17.61:

- **130 is the busy host.** At 13:54 MSK: 16 cores (`nproc`), load 73.43 /
  67.64 / 65.67; memory 32,093 MB, 14,654 MB available, swap 8,621 of
  32,767 MB used; `/` 296 GB with 4.0 GB free (99%). At 18:30 MSK: load
  43.44 / 39.84 / 31.79, 21,353 MB available, 20 GB free (94%).
- **178 swings.** Load 1.91 / 9.65 / 15.25 at 13:54; the same day its lane
  gate refused runs at "0 idle cores of 32, below the floor of 10 (load
  52.56)", load 73.91 and load 78.92. 178 has 32 cores and 62 GB (MEASURED
  2026-11-21 in `admit-check-host-runs-by-a-core-budget`, approved on
  `lane/check-host-cap-1121`, not on main).
- **Link 130 to 178.** `ping -c 20`: rtt avg 41.132 ms (min 40.628, max
  46.770); a new `ssh` connection 0.80 to 0.97 s. This is the cost of a
  harness reading a peer's live account count over SSH (D2).
- **A workspace over a network file system** (computed from the RTT and
  counted files, not measured): the warm checkout `~/orch/rv-check-1124`
  holds 19,329 files under `_build` (428 MB), 10,807 under `deps` (116 MB)
  and 12,911 tracked files; a no-op `mix compile` stats each of the 43,047,
  so one cold stat pass at one round trip per file is 1,769 s (29.5 min),
  and a full compile's about 19,000 closed files add 13 min of round trips.
  This is why a harness runs its workspaces on its own disk (D4), which
  answer 1 also decides.
- **RESHER's off-limits directories.** RESHER's `CLAUDE.md` (line 11 at
  `resher@0586cedac9bc`) forbids reading `*/UNF_3.0.14.159/**` and
  `*/cleanroom/**`; `git ls-tree -r --name-only main` of
  `/srv/git/resher.git` lists no path under either name, so a harness on
  another host that clones the mirror carries none of them.

What exists, cited:

- Accounts: the host pool and its rows,
  `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:12`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:14`,
  `packages/lagrange_host/lib/lagrange_host/loop_rows.ex:48`; the turn sum,
  `lagrange@4c48c58f6:packages/lagrange_host/priv/ansible/roles/loop_host/tasks/turns.yml:8`;
  the take and its signed-out hold,
  `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:108-128`; the
  2026-11-13 sign-in loss,
  `openspec/changes/hold-a-loop-through-a-sign-in-loss/proposal.md:3-16`.
- Every turn runs on the harness's own host today: `sudo -n lagrange-as
  USER` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:14`), and
  `lagrange-as` execs on the same machine
  (`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:79`).
  Phase 1 keeps it so.
- Fleet rows and roles: `packages/lagrange_host/lib/lagrange_host/fleet.ex:11`;
  the person step `mix host.fleet add` for 130, 178 and 217 is unticked
  (`openspec/changes/archive/2026-12-29-describe-the-host-fleet-in-one-file/tasks.md:27`).
- The orchestrator's view of several loop hosts, approved and unbuilt:
  `openspec/changes/connect-the-orchestrator-to-its-loop-hosts/proposal.md:3-18`.
- Mirrors: forward chain,
  `openspec/changes/archive/2026-12-29-describe-the-host-fleet-in-one-file/proposal.md:9-14`;
  the loop mirror per product and the refusal of work pushes elsewhere,
  `openspec/changes/name-each-repositorys-mirror-once-and-end-empty-turns/proposal.md:32-40`.
- Products a host may not hold: Axonn on dev1,
  `openspec/changes/archive/2026-12-29-build-only-the-products-a-host-declares-in-the-canary/design.md:22`.

## Withdrawn ids

`run-loop-turns-on-the-check-host-under-their-own-account` is withdrawn by
the owner's answer 1 and its directory deleted. Its ids were claimed on
origin with `mix gatehouse.openspec.id_next --claim` (refs
`refs/ids/deployment/FR-585`, `FR-586`, `refs/ids/coding-loop/FR-838`,
`FR-839`, `FR-840`, made from `draft/anyhost-1124`). The tool frees a claim
only when the base branch declares the id (`verification/FR-1158`, S4) and
has no release command, so these five stay held and are withdrawn: no
change on this branch declares them, and none may reuse them.

## Decisions

### D1. Harness hosts in the fleet

Options: (a) a new registry; (b) the fleet file plus the probe's last
readings (recommended); (c) the estate file of
`declare-the-estate-and-check-every-connection`. Recommendation: (b). The
fleet file already lists every host, its role and products and is what the
converge reads. A row of any role, including `:check`, takes `harness:` with
the accounts signed in there and the products whose runs that harness may
take; a future harness on 178 is one such row and a converge, nothing more.
`never:` lists products the host may not hold. Measured facts (toolchain
pins, Playwright, qpdf, Postgres connections left, cores, memory, disk) come
from `mix host.probe`. A harness product that is also in `never:` fails the
derive, naming the row and the product.

### D2. Accounts: a fleet pool with per-host sign-in and a recorded exception

- An account is a Claude login; its rate limit is per account. The fleet
  file lists `accounts:` with `name`, `turns` and `home` (the host whose
  loops own it); today it lists the two accounts of 130 only, and an account
  gains a host when that host's harness row exists and a person has signed
  the account in there. Each harness row lists where each account is signed in
  there (`user:` or `dir:`), as `lagrange_loop_claude_accounts` does on one
  host today. The converge derives each host's `lagrange_loop_claude_accounts`
  from it.
- A person signs each account in once per host (`claude /login` as that
  user or with that `CLAUDE_CONFIG_DIR`). The platform reads only
  `claude auth status`; it never copies, reads or moves a credential file,
  and never sets a token.
- **Turn limit.** `turns` becomes a fleet count: a harness counts the
  account's live turns over every host before it takes it. For an account
  another harness also uses, it reads that harness's live count per account
  (`mix lagrange.loop accounts --json` over SSH, 0.8 to 1 s a connection,
  at most 60 s old), and a stale or failed read counts as `turns` (full), so
  an error gives fewer turns, never more. The per-host limit of
  `coding-loop/FR-321` stays per host.
- **Rate-limit hold.** A limit refusal on any host places the hold in the
  canonical loop store with its `until`; every host's take skips the
  account until then. No host keeps a reserved share (decision 7).
- **Sign-in expiry on one host.** A not-signed-in stream on host H places a
  hold on (account, H) only; the probe row of H names the command a person
  runs there; the account keeps running on other hosts. With no account
  left, the run waits, as `hold-a-loop-through-a-sign-in-loss` decided.
- **The Axonn exception (answer 3, decision 6).** Options: (a) lift `never:`
  for Axonn on dev1; (b) let Axonn's harness elsewhere take a dev1 account
  under a recorded exception (chosen); (c) no borrowing. The owner keeps
  Axonn off dev1 for now and wants to use dev1's tokens sometimes, so (b): an
  `exceptions:` entry `%{product: "axonn", account: NAME, since: DATE,
  until: DATE, by: PERSON, reason: TEXT}` lets a harness of Axonn on another
  host take account NAME although NAME's home lists Axonn in `never:`, for
  at most half of NAME's `turns` (fleet count, rounded down, at least 1) and
  only before `until`. The entry names one account; a second account needs
  a second entry. Axonn's source,
  mirror and keys stay off dev1; only the account is shared, signed in by a
  person on Axonn's host. Each such turn's event carries `exception:` with
  the entry, and `mix lagrange.loop accounts` lists the turns taken under
  it. Without a live entry, or past its cap, the take refuses, naming the
  rule.

### D3. One canonical mirror per product

Options: (a) every host's mirror writable and forwarding (today); (b) one
canonical mirror per product, the others fetch caches (recommended); (c) no
mirror on harness hosts, every fetch over the link. Recommendation: (b).
The canonical mirror is the loop mirror of `deployment/FR-557`. A cache is
refreshed by the canonical mirror's `post-receive` forward, which exists,
and refuses work pushes (`coding-loop/FR-781`). A worktree of a harness on
any host fetches from its host's cache and has `pushurl` set to the
canonical URL, so a lane on a local harness and the loop push to one place.
A fetch that finds the cache behind a ref the runner expects fetches that
ref from the canonical mirror directly.

### D4. Workspaces stay on the harness's host

Options: (a) the harness, its worktree, tools and hooks on one host
(recommended, and answer 1); (b) files over sshfs or NFS; (c) tools run on
another host over SSH or MCP. (b) costs the computed 29.5 min stat pass and
13 min of write round trips at 41 ms, and a hard mount turns a link loss
into a hung turn. (c) makes each tool call a round trip and leaves the
plugin's commit hooks where the files are not. The run row records
`harness_host`, so status and the console say where each run lives. Gates
keep routing heavy runs to check seats as today; that is a gate, not a
workspace.

## Risks / Trade-offs

- [Two harnesses read each other's counts] → a stale read counts as full.
- [A fleet-wide hold idles an account everywhere] → decided: the hold is
  fleet wide with no reserved share (proposal, `## Decisions`, 7).
- [The Axonn exception outlives its reason] → the entry carries its end
  date and person and is capped at half the account's `turns`.
- [Probe facts age] → used only as filters for a harness's products; a
  run that fails on a missing tool parks with the tool named.

## Migration Plan

Hosts with no `accounts:` in the fleet keep their own
`lagrange_loop_claude_accounts`. The first converge with `accounts:` writes
the same rows; turns run as before until a second host's harness signs an
account in.
