## Decisions

The node flags go in a vm.args file named by `RELEASE_VM_ARGS`. An Elixir release passes `$RELEASE_VM_ARGS` to `start`, `daemon` and `eval`, and `$RELEASE_REMOTE_VM_ARGS` to `rpc`, `remote` and `stop`, so the release's own scripts already split the node's flags from a client's. Any `ERL_*FLAGS` variable reaches every command that loads the environment.

The flags file holds both `-kernel` lines: the distribution listen range and `sync_nodes_optional` with `sync_nodes_timeout`. Both describe the slot node, and both harm a client: the first takes a port the node holds, the second makes the client wait for a peer it never needs.

`eval` still reads the file. It starts no distribution, so neither line does anything there, as before when `ERL_FLAGS` and `ERL_ZFLAGS` reached it through the same environment.

## Reuse

- The release script's `RELEASE_VM_ARGS` and `remote.vm.args` split: adopted; it is the Elixir release's own mechanism.
- `priv/bin/render.sh`: adopted in the tests to render the templates with the pinned ansible-core.
- `:peer` with `-args_file`: adopted in the slot nodes test, so the peers parse the rendered line the way erl parses it on a slot.

## Alternatives

An `env.sh` that sets the flags only for `start` and `daemon` was rejected: `env.sh` belongs to each product's release, so every product would carry an overlay and an upgrader for a platform concern.

Setting the flags on the unit's `ExecStart` was rejected: the unit is a template for every slot, and the peer list differs per slot.
