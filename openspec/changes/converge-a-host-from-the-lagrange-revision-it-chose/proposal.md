## Why

The host repositories of the check host 178 and the loop host 217
(`check-host-178`, a scaffold written by hand on 2026-11-20) take
`lagrange_host` as a path dependency on `LAGRANGE_PATH`, else on
`deps/lagrange` (the path form of `./README.md:30`), which they never fetch. They pin no Lagrange revision:
`mix.lock` has no `lagrange` entry, so `mix host.converge` converges from
whatever the checkout `LAGRANGE_PATH` names holds, in practice the main
checkout on the orchestrator's Mac.

Three fixes were not on `main` yet when 178 and 217 needed them: the
lane-gate script, the `phx_new` archive task and the lane-gate env
(`run-loop-checks-on-a-check-host`, tasks 2.6 to 2.8). The orchestrator
installed them on the hosts by hand. Nothing on the host says which
Lagrange revision wrote its managed files, so the next converge from the
main checkout silently puts the old files back, and no probe tells a
person beforehand. `packages/lagrange_host/lib/mix/tasks/host.converge.ex`
prints no revision, and `packages/lagrange_host/priv/bin/probe-loop.sh`
reads none.

The record must survive a converge of one role by its tag
(`deployment/FR-477`, change `converge-one-role-of-a-host-by-its-tag`), so
this change builds on it.

## What Changes

- **A converge names and records the revision it converges from
  (`deployment/FR-474`).** `mix host.converge` prints the commit of the
  Lagrange checkout that holds the `lagrange_host` it runs, and whether it
  is the repository's pin (the `lagrange` entry of `mix.lock`, the
  `lagrange_source/1` form of the Lagrange README). A repository with no
  pin, or a checkout other than the pin, gets a `warn` row naming both; the
  converge goes on. On a loop host the `loop_host` role writes the commit,
  its ref and the converge's tags to `/etc/lagrange/lagrange-source`, under
  any tag selection.
- **A converge of one host from a branch (`deployment/FR-475`).**
  `mix host.converge --host NAME --lagrange REF` resolves `REF` in the
  Lagrange checkout (fetching it from `origin` when the checkout lacks it),
  makes a shared clone at that commit under `_build/lagrange/<commit>` and
  runs the same converge again with `LAGRANGE_PATH` naming the clone. It
  refuses without `--host`, so one branch reaches one host.
- **The probe says where a host's files come from (`deployment/FR-476`).**
  `mix host.probe --loop`, and so every loop host converge, reads the
  host's record and warns when its commit is not the one this repository
  converges from, naming both commits, their refs and the host's tags, and
  `mix host.converge --check --host NAME` to list the files the next
  converge would rewrite.

## Non-Goals

- A pin in the host repository's code: the pin is the repository's own
  `mix.exs`/`mix.lock` in the README's `lagrange_source/1` form. Moving
  `check-host-178` and the 217 repository onto it is a commit in each host
  repository, not in Lagrange.
- Product hosts and `kind: :host` plays: a product converges from its own
  locked pin already. Recording the revision there can follow when a host
  play is observed drifting.
- Listing the differing files in the probe: `--check --diff` already lists
  them and takes a full play; the probe names the command.
- Pinning to `stable-*` tags: `pin-products-to-a-stable-release-tag`.

## Impact

- `packages/lagrange_host`: a `LagrangeHost.Source` module,
  `mix host.converge` (`--lagrange`, the source row, one extra variable),
  `LagrangeHost.LoopProbe` and `priv/bin/probe-loop.sh` (one spec), the
  `loop_host` role (one task file, one default).
- Overlaps checked: `check-drift-against-the-tree-it-read` records the
  tree in a product's drift summary, not a host's converge source;
  `pin-products-to-a-stable-release-tag` pins products, not host
  repositories; `converge-a-loop-host-in-one-command` and
  `retire-the-loop-hosts-hand-stopgaps` own the roles, not the revision.
