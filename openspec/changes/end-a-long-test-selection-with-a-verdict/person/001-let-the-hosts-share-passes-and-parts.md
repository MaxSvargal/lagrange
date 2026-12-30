Recommended: run it once the code of this change is installed on both check hosts
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop

# Let the two check hosts read each other's passes and take each other's parts

In the inventory, add to the `env` of the product's row in the lane gate of each check host:

| Host | Variable | Value |
|---|---|---|
| check-178 | `GATEHOUSE_SHARED_PASSES` | the other host as `ACCOUNT@HOST:PATH` of the product's pass store |
| dev-server | `GATEHOUSE_SHARED_PASSES` | the same, naming check-178 |
| both | `GATEHOUSE_PARTS` | `1` |

`PATH` is the store the product's `.gatehouse.exs` names, `~/` included: the listing expands it on the other host. `GATEHOUSE_SHARED_PASSES` alone is safe to set first. A store that cannot be read prints one line and the gate goes on with its own.

Before: as the gate account of each host run `ssh -o BatchMode=yes ACCOUNT@HOST true`. It was not checked from dev-server to check-178.

After: the next gate on each host prints how many shared passes it merged, and a selection longer than the wall prints `cut into N parts`.

Task 3.1 of tasks.md.
