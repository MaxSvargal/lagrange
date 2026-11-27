## Why

The owner asked for one convenient interface that connects every part of
the platform correctly. A read-only analysis of the wiring on 2026-11-20
(orchestrator; Lagrange `main` at 73c149197, the host repository
`dev-server-host`, RESHER, Axonn, Reelsberry, ash_sdui and light SSH reads
of the dev server) found about 20 connections between the workstation, the
host mirrors, the loops, the prepush seats, the steward and staging. Their
facts are spread over 9 kinds of files on 3 machines, and 10 of the
connections have no check at all. The host side has one declaration
(`lagrange_loop_repos` in the host repository's inventory). The workstation
side has none: remotes, upstreams, pins, consumer directories and the
handback host are written by hand into `.git/config`, `mix.exs`,
`mix.lock` and `.gatehouse.exs`, and nothing compares them with each other
or with the host.

Drift found on 2026-11-20 that no command reports:

- The dev server's address is written in 7 places: the inventory's
  `hosts.yml`, Lagrange's `.gatehouse.exs` `handback: [host:]`
  (`./.gatehouse.exs:229`), two git remotes, a RESHER gate tool's mirror
  regex, RESHER's docs and `loop: [staging: [host:]]` in two products.
- The `server` remote of Lagrange connects as `dev1@`, RESHER's as `dev2@`;
  ash_sdui, Axonn and Reelsberry have no `server` remote.
- RESHER's local `main` tracks GitHub `origin`, 667 commits behind the
  mirror, so `Gatehouse.Base.mirror/2`
  (`packages/gatehouse/lib/gatehouse/base.ex:134`, upstream read at `:276`)
  judges against GitHub and a handback is refused.
- RESHER pins Lagrange 80f15b1a8, 855 commits behind Lagrange `main`;
  Axonn pins `main` (no commit); Reelsberry pins 11d45d79. Nothing reports
  a pin's age.
- Lagrange's `openspec: [consumer_roots:]` (`./.gatehouse.exs:325`) names
  `../axonn-elixir`, `../reelsberry` and `../resher`; on the host and in
  prepush seats none exists, so every run prints an advisory that can
  never pass.
- The loop owner's `~/.gitconfig` on the host repeats an insteadOf
  rewrite that `/etc/lagrange-loop.gitconfig` already holds.
- 126 recent rows of the host's verdict stream name repository `shop` and
  1 names `product`: no repository of that name exists, so a test or tool
  writes fixture rows into the real stream.

Each of the seven failures the analysis traced (steward deploys that never
ran, a mirror hook the converge removed, the consumer advisory, a pass
imported from the wrong seat, a handback refused on GitHub's `main`, a stale
pin, a loop CLI that needs environment prefixes) is a fact written in two
places that differ, or one that nothing reads.

## What Changes

- **One estate file declares hosts and repositories
  (`deployment/FR-491`).** `ops/platform.exs` in the host repository
  holds the hosts (address, user, mirror root, loops, prepush seats,
  steward checkouts) and the repositories (role, host, branch, public URL,
  forward or `never` with a reason, pins with their raise mode, loop,
  prepush, staging, steward entries). Consumers are derived from pins. It
  is read without evaluating code, and a value that holds a credential is
  refused.
- **Every command finds the same estate (`deployment/FR-492`).**
  `LAGRANGE_ESTATE`, else the host copy `/etc/lagrange/platform.exs`, else
  the workstation pointer `~/.config/lagrange/estate.exs`, which names the
  estate and the checkout directories that differ from `../<name>`. The
  current repository is found by its remote URLs, not by its directory
  name. Without an estate every caller behaves as today.
- **The host's rows, policy and copy are generated
  (`deployment/FR-459`).** `mix lagrange.host.playbook` writes the
  connection keys of each loop row, the insteadOf rewrites, the forward
  rows, the steward entries and the inventory's host address from the
  estate, and the `loop_host` role installs the estate as
  `/etc/lagrange/platform.exs`. A key declared both in the estate and by
  hand is refused, so nothing is declared twice.
- **`mix lagrange.platform show [REPO] [--json]` prints the resolved
  facts (`deployment/FR-460`)**, so a script or a product asks instead of
  writing an address.
- **`mix lagrange.platform check` reports every connection
  (`deployment/FR-461` to `deployment/FR-464`).** One `ok|warn|fail` row
  per connection, each `warn` and `fail` followed by the command or edit
  that fixes it: `remote:`, `upstream:`, `ahead:`, `pin:` and `consumer:`
  on the workstation; `host:`, `forward:`, `insteadof:`, `converge:` and
  `address:` for mirrors and addresses; `seats:`, `steward:`, `staging:`
  and `stream:` for the loops. One SSH command per host; nothing is
  written anywhere.
- **`mix lagrange.platform connect` fixes the workstation's wiring only
  (`deployment/FR-465`):** the `server` remote's URL, the upstream of the
  base branch and the pointer. It never pushes, converges, raises a pin or
  touches a key.
- **The loop's hosts come from the estate when there is one
  (`coding-loop/FR-404`, modified).** The user-scope hosts file of
  `connect-the-orchestrator-to-its-loop-hosts` stays the fallback; a
  repository the estate declares takes its host from there, and
  `hosts add` names the estate file to edit instead.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-host`: adds `deployment/FR-459` to `deployment/FR-465`, `deployment/FR-491` and `deployment/FR-492`.
- `coding-loop`: modifies `coding-loop/FR-404` (an approved change's
  requirement, not yet archived).

## Builds on and supersedes

| Item | State on 2026-11-20 | Relation |
|---|---|---|
| `connect-the-orchestrator-to-its-loop-hosts` (`coding-loop/FR-404`) | approved, 0/14 | amends FR-404: the user-scope hosts file is the fallback, the estate wins for a repository it declares. Its `hosts check` reports the `host:` rows of this check (design D10) |
| `pass-every-repository-the-steward-policy-names` (lane `lane/steward-every-repo-1120`) | approved | builds on: its per-repository checkouts (`coding-loop/FR-624`) are what the `steward:` row reads; this change generates the policy entries it passes |
| `stage-a-main-whose-host-prepush-row-is-green` | approved, 0/3 | builds on: the `staging:` row compares the deployed commit with the newest green `main` row it starts deploying |
| `fix-three-loop-host-silences-found-on-1119` | approved, 0/9 | builds on: its steward-checkout and converge-marker silences become the `steward:` and `converge:` rows |
| `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror` (`coding-loop/FR-595`) | approved, 0/3 | the `ahead:` row reports the same fact on demand; the loop's item stays there, and `take-the-mirror-and-seat-from-the-estate` points it at the estate's mirror |
| `deployment/FR-247`, `FR-250`, `FR-251`, `FR-302`, `FR-305` (rows, profile, probe, insteadOf, mirror-only) | live code | builds on: the rows' connection keys become generated; `LoopRows` validation is kept |
| `deployment/FR-303` (forward) in `stabilize-the-loop-and-main-gate` | approved | the `forward:` row reads what it installs; generating forward rows from the estate is this change, installing the key is the forward change |
| `platform/FR-277` (a pin on the framework's `main`), `platform/FR-271` | approved / live | builds on: the `pin:` row reports the same reachability on demand and adds the age |
| `mix host.probe --loop` (`deployment/FR-251`), `LagrangeHost.LoopProbe` | live | reused: the check sends one host script the way the probe does |

## Non-Goals

- Raising a pin, and forwarding a mirror to GitHub: a sibling change drafts
  both. This change reports a stale pin and a missing forward and names the
  command; it acts on neither.
- One steward pass per repository: `pass-every-repository-the-steward-policy-names`.
- Taking "the mirror" and the prepush seat from the estate in gates,
  handback and pass import, the `lagrange-loop` wrapper, and removing
  `handback:` and `consumer_roots:` from Lagrange's `.gatehouse.exs`:
  `take-the-mirror-and-seat-from-the-estate`, which depends on this change.
- MCP entries of a harness: `connect-the-orchestrator-to-its-loop-hosts`
  (`coding-loop/FR-405`, its `--check`) owns them.
- Writing to a host, a remote or a product's tracked files from `check` or
  `connect`. Every host change stays `mix host.converge`.
- Moving a host's operational settings (env, serve options, memory
  ceilings, accounts) into the estate. The estate holds connections only.
- Renaming the host repository `dev-server-host` (see design, Open
  questions).

## Metric

- Connections with no check: 10 of about 20 on 2026-11-20 (analysis,
  connection map). Target: 0, each reported by a row of `check`.
- Places that declare the dev server's address: 7 on 2026-11-20. Target: 1
  (the estate), with every other occurrence a `warn address:` row.
- Failures of the seven kinds found by accident (a refused handback, a
  silent steward, a lost hook): 7 between 2026-11-13 and 2026-11-20 from
  the orchestrator's notes. Target: each named by a `check` row before it
  costs a run.

## Impact

- `packages/gatehouse`: new `Gatehouse.Estate` (the reader, the lookup and
  the per-repository facts); no caller changes in this change.
- `packages/lagrange_host`: new `LagrangeHost.Platform` (generation, show,
  check, connect) and `Mix.Tasks.Lagrange.Platform`; the host script of
  `LagrangeHost.LoopProbe` gains the readings the host rows need;
  `LagrangeHost.LoopRows` merges generated and hand-written rows;
  `gatehouse` becomes a runtime dependency (today test only).
- `packages/lagrange_kernel`: `Mix.Tasks.Lagrange.Host.Playbook` derives
  `platform.yml` and `hosts.yml` when the host repository holds an estate.
- `packages/lagrange_host/priv/ansible/roles/loop_host`: one task installs
  `/etc/lagrange/platform.exs`; the rows read generated keys.
- `packages/lagrange_loop`: `Lagrange.Loop.Hosts` (of
  `connect-the-orchestrator-to-its-loop-hosts`) reads the estate first.

## Consumers

- The host repository `dev-server-host`: moves the connection keys of its
  `lagrange_loop_repos` rows, its steward entries and its host address
  into `ops/platform.exs` once; `mix lagrange.host.playbook --check` keeps
  them from coming back by hand.
  Cost: one estate file and one converge. Escape hatch: delete
  `ops/platform.exs`; the playbook and the rows behave as today.
- RESHER: no file changes. `check` reports its `server` user, its
  upstream, its pin's age and the address in its gate tool.
  Cost: none until it acts on a row. Escape hatch: ignore the rows; nothing
  is enforced.
- Axonn and Reelsberry: reported by `pin:` and `consumer:` rows when the
  estate declares them, from any machine that has their checkout.
  Cost: none. Escape hatch: leave them out of the estate.
