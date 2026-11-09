## Why

An operator loads a slot's environment file to run `bin/<product> rpc` or `remote` against the running slot. That file carried the slot node's own flags. `ERL_FLAGS` pinned the distribution port, so the client died with `eaddrinuse`. `ERL_ZFLAGS` named the peer slot for `sync_nodes_optional`, so every client waited the full 2 s `sync_nodes_timeout` whenever the peer slot was down, which is most of the time.

## What Changes

- The slot node's flags (its distribution port and the peer nodes it waits for at boot) move to `/etc/<product>/slot-<slot>.vm.args`, rendered from the slot table.
- The slot environment names that file as `RELEASE_VM_ARGS`. The release's `start`, `daemon` and `eval` read it; `rpc`, `remote` and `stop` read the release's `remote.vm.args` instead.
- The slot environment carries no `ERL_FLAGS` or `ERL_ZFLAGS`.

## Non-Goals

- No change to the slot table, the ports, the peer list or the 2 s peer wait the slot node itself takes at boot.
- No `rel/` overlay in any product. The release's own `vm.args` is replaced on a slot, and no product customizes it today.

## Capabilities

### New Capabilities

### Modified Capabilities

- `deployment`: `deployment/FR-086` covers the slot's node flags file, keeps the node flags away from the release's client commands, and gains a scenario for `rpc` beside a running slot.

## Impact

`packages/lagrange_host/priv/ansible/roles/platform/templates/slot.env.j2`, the new `slot.vm.args.j2`, `roles/platform/tasks/units.yml`, the cohost Molecule stand-in node, and the slot tests in `lagrange_host` and `lagrange_engine`. A host takes the files at its next converge, and each slot reads them at its next start.
