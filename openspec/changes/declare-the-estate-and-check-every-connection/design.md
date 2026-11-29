## Context

The platform's connections (workstation remote, mirror, forward to the
public repository, loop clone, prepush seats, steward checkout, staging,
pins between repositories, consumer directories) are facts written by hand
in `.git/config`, `mix.exs`, `mix.lock`, each repository's `.gatehouse.exs`
and the host repository's inventory. The analysis of 2026-11-20 found
about 20 such connections, 10 with no check, and seven failures in one week
that were two copies of a fact that disagreed, or a fact nothing read.

The operator here is the owner and the orchestrator sessions. What they
want is one place to declare the wiring, one command that says what is
wrong with a line that fixes it, and one command that fixes the
workstation's half. Everything on a host stays `mix host.converge`.

Tooling is Lagrange's and products configure it (`.gatehouse.exs`
extension points); generic code lives in Lagrange and names no product.
So the estate, which names products and the host's address, cannot live
in Lagrange.

## Goals / Non-Goals

Goals: one declaration of hosts and repositories; one lookup every command
shares; host rows and policy generated from it; a read-only check with a
fix per row; a workstation-only connect.

Non-goals: see the proposal. In short: no pin raise, no forward install,
no change to the gates' base or the pass import (change
`take-the-mirror-and-seat-from-the-estate`), no writes to a host from
`check` or `connect`.

## Decisions

### D1. The estate lives in the host repository

`ops/platform.exs` next to `ops/host.exs` in `dev-server-host`. The host
repository already declares the host (`ops/host.exs`, the inventory) and is
the one place that may name products and an address.

Rejected:
- In Lagrange: Lagrange would name RESHER, Axonn and the dev server's
  address, against "generic in Lagrange, product in RESHER".
- One file per product (`.gatehouse.exs` `estate:`): the host and its seats
  would be declared once per product, the drift this change removes.
- The Ansible inventory itself: YAML group vars are not readable by the
  gates without Ansible, and they hold operational settings the estate
  leaves out.
- Only a user-scope file (like `hosts.json` of `coding-loop/FR-404`): the
  host would have no copy, and two operators would hold two estates.

### D2. Literal-only read

`Code.string_to_quoted/2` and a walk that accepts only literals; no
`Code.eval_file`. The host copy is read by commands that run as root
(converge) and as the loop owner; an evaluated file in a repository is code
those accounts would run.

Rejected:
- `Code.eval_file` as `LagrangeHost.load/1` does for `ops/host.exs`: fine
  for a file only the converge reads on the workstation, not for a file
  copied to the host and read by every gate.
- YAML or JSON: no atoms or keyword lists, a second syntax next to
  `ops/host.exs`, and no line numbers for refusals without another parser.

### D2a. A forward names no key

`forward` is `[to: :public]` or `[never: REASON]`. An earlier form of this
draft took `[to: :public, key: PATH]`; `key:` was removed on 2026-11-20 by
the orchestrator's decision for the sibling draft
`forward-each-mirror-as-declared`, where each repository's forward key
sits at a fixed path on the host (`deployment/FR-468`). The estate then
holds no key path at all, and the reader's credential refusal has nothing
to let through. The raise modes stay `:after_green_main` and `:manual`, as
that draft reads them.

Rejected: a `key:` path in the estate (one more place to name a key, and a
path the credential guard would have to tell apart from key material).

### D3. The reader is `Gatehouse.Estate`, the commands are `LagrangeHost.Platform`

The brief put all of it in `LagrangeHost.Platform`. The gates
(`Gatehouse.Base`, handback, pass import, `verification/FR-058`) must read
the estate in change `take-the-mirror-and-seat-from-the-estate`, and
`gatehouse` has no dependency on `lagrange_host`. The reader (parse,
validate, locate, per-repository facts) goes in `gatehouse`; generation,
`show`, `check` and `connect` go in `lagrange_host`, which gains
`gatehouse` as a runtime dependency (today a test one).

Rejected:
- Reader in `lagrange_host` with `gatehouse` depending on it: makes the
  gate package depend on host provisioning.
- A new package `lagrange_estate`: one more app and release entry for one
  module of about 300 lines.

### D4. One lookup order

`LAGRANGE_ESTATE`, then the host copy `/etc/lagrange/platform.exs`, then
the workstation pointer `~/.config/lagrange/estate.exs`
(`deployment/FR-492`). On a host the copy the converge installed wins over
anything a person left in a home directory; on a workstation there is no
copy and the pointer names the host repository's checkout, so edits are
seen at once without a converge. The current repository is matched by
remote URL before directory name because `../axonn-elixir` is the
repository `axonn`.

Rejected:
- Walking up from the current directory to find `ops/platform.exs`: works
  only inside the host repository.
- Reading the estate from the host over SSH on the workstation: every
  gate would need the network.

### D5. Generated keys merged with hand-written rows by name

`platform.yml` holds the connection keys; `lagrange_loop_repos` keeps the
operational keys (env, assets, serve options). `LoopRows` merges them by
name and refuses a key set in both, so each key has one owner.

Rejected:
- Moving all of `lagrange_loop_repos` into the estate: the estate would
  hold env and memory settings, which are the host's business, and every
  host change would touch the estate.
- Ansible reading `ops/platform.exs` with a lookup plugin: a second reader
  of the format, in another language.

### D6. One SSH script per host

The check sends one script per host through the transport of
`LagrangeHost.LoopProbe` and reads `key<TAB>value` lines: converge marker,
hooks, gitconfig lines, seat clones, steward checkouts and log tail, deploy
refs, verdict stream tail, host copy hash. Tests stub `ssh` with a script
that prints a fixture.

Rejected:
- One SSH call per row: 20 to 40 connections per run and a partial answer
  on a slow link.
- Reading the host through `mix host.status`: it runs the full status
  script and prints prose, not facts.

### D7. The address row scans code and config, not prose

`git ls-files` minus `*.md`, `openspec/**`, the estate and the generated
files. A runbook may name the host; a tool must ask the estate
(`show --json`).

Rejected: scanning everything (every runbook would warn) and scanning
nothing (RESHER's gate tool regex stays invisible).

### D8. `connect` is workstation-only

It writes the mirror remote, the upstream and the pointer, nothing else.
A host change is `mix host.converge`, a pin raise is
`mix lagrange.upgrade`, a forward is the forward change. Every fix `check`
cannot apply names its command.

Rejected: a `--fix` on `check` that also converges (writes to a host from
a read command), and a `connect` that edits `mix.exs` (a pin raise is a
reviewed commit, not wiring).

### D9. The task is `mix lagrange.platform`

`check`, `show`, `connect` span the workstation, the mirrors and the
loops. `mix host.*` is one host's provisioning, `mix gatehouse.*` is the
gates.

Rejected: `mix host.platform` (reads as one host) and
`mix gatehouse.estate` (the gates are one reader of many).

### D10. `hosts check` and `check` share the host rows

`coding-loop/FR-404`'s `hosts check` keeps its `ready|no_loop|unreachable|denied`
states; for a repository the estate declares it takes the host from the
estate, and its SSH read is the same script as D6. One reading, two
views: `hosts check` for "can my loop run there", `platform check` for
"is everything wired".

### Reuse record

- `LagrangeHost.Report.item/4` and `finish/4`: the row and summary format
  of `mix host.status`; `check` prints through it.
- `LagrangeHost.LoopProbe.items/4` and its SSH transport: reused for the
  host script (D6).
- `LagrangeHost.LoopRows.check/5` and `LagrangeHost.Inventory.loop_rows/2`:
  extended to merge generated keys; their validation is kept.
- `LagrangeHost.Playbook.drift/write` and `mix lagrange.host.playbook
  --check` (`packages/lagrange_kernel/lib/mix/tasks/lagrange.host.playbook.ex`):
  extended to write `platform.yml` and `hosts.yml`; no new task.
- `Lagrange.Loop.Hosts` of `connect-the-orchestrator-to-its-loop-hosts`:
  reads the estate first (`coding-loop/FR-404/S5`).
- `Gatehouse.Base.upstream/2` (`packages/gatehouse/lib/gatehouse/base.ex:276`):
  the `upstream:` row reads the same `@{upstream}`.
- `mix host.logs` (`deployment/FR-251` family): the next step of a silent
  steward.
- `mix lagrange.upgrade` (`packages/lagrange_gen`): the next step of a
  stale platform pin.
- `platform/FR-277` reachability check of a pin: the `pin:` row reuses its
  `merge-base --is-ancestor` reading and adds the count.

## Risks / Trade-offs

- **The estate becomes a single point of wrong facts.** A typo there is a
  typo everywhere. Mitigation: refusals by key path (`deployment/FR-491/S2`),
  and `check` compares every generated fact with the real one.
- **Two sources during migration.** Until `dev-server-host` moves its keys,
  rows are hand-written and the estate is absent; every caller keeps
  today's behaviour (`deployment/FR-492/S3`). The duplicate-key refusal
  (`deployment/FR-459/S2`) stops the half-moved state from lasting.
- **The host script grows.** It reads about ten facts; each is a file stat
  or a `tail`, bounded by the 1000-row stream tail.
- **`gatehouse` becomes a runtime dependency of `lagrange_host`.** It
  pulls no extra deps (gatehouse has none of Lagrange's).

## Forward review

### Related changes

- `connect-the-orchestrator-to-its-loop-hosts` (approved, 0/14): amended
  by the MODIFIED `coding-loop/FR-404`. If it archives first, the
  modification applies to the main spec; if this change lands first, its
  delta carries FR-404's full text. Either order validates.
- `pass-every-repository-the-steward-policy-names` (approved): its
  per-repository checkouts are what `steward:` reads; independent.
- `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror`
  (approved): same fact as `ahead:`; the loop item stays.
- `stage-a-main-whose-host-prepush-row-is-green`,
  `fix-three-loop-host-silences-found-on-1119`: their outputs are what
  `staging:`, `steward:` and `converge:` read.
- The sibling pin-raise and forward drafts (`lane/platform-pins-forward-1120`):
  read `pins` and `forward` from the estate once both land; this change
  only reports.
- `take-the-mirror-and-seat-from-the-estate`: depends on this change.

### Options

Two-way door. The estate is a new file; deleting it returns every caller
to today's behaviour. No stored data changes; `connect` changes only git
config the operator can set back.

### Load and time budget

`check`: one SSH command per host (connect timeout 10 s, run about 1 s),
one `git ls-remote` per repository (about 0.5 s each over SSH), one
`git ls-files` and line scan per checkout (under 1 s for Lagrange's
~6000 files). About 5 s for today's 1 host and 6 repositories, sent in
parallel per host.

### Complexity

Rows O(repositories + pins + consumers + hosts). Address scan
O(tracked bytes). Stream row O(1000).

### Resource bounds

The stream tail is capped at 1000 rows and the steward log at its last
24 hours. No row keeps state between runs.

### Recursion and re-entry

None. `check` and `connect` call no Mix task that calls them.

## Open questions

1. **Rename `dev-server-host`, or add more hosts to it?** Options: keep the
   name and add hosts as entries; rename to `platform-host` once a second
   host exists; one repository per host with one estate in the first.
   Recommendation: keep the name, add hosts as entries; rename only when a
   second host is real.
2. **Where the reader lives.** Options: `gatehouse` (D3); `lagrange_host`;
   a new package. Recommendation: `gatehouse`, because the gates are its
   first non-host readers.
3. **Archive order with `connect-the-orchestrator-to-its-loop-hosts`.**
   Options: archive that change first, then this one modifies the main
   FR-404; or land this first with FR-404's full text in its delta.
   Recommendation: archive that change first; this change's tasks for
   FR-404 wait on its `Lagrange.Loop.Hosts`.
4. **Which writer puts `shop` and `product` rows into the host's stream.**
   Options: find it now from the rows' commits; let `stream:` name it and
   fix it in its own change. Recommendation: the latter; `stream:` gives
   the counts and the next step names the fix.
5. **Does `check` run in the loop?** Options: as a `mix lagrange.loop
   status` item; on a timer on the host; only by hand. Recommendation: by
   hand and from the orchestrator's cycle first; a status item after a
   week of rows without false alarms.
