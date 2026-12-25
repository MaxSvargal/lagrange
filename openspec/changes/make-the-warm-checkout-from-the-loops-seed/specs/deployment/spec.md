## ADDED Requirements

### Requirement: `deployment/FR-12240` - the shim makes and keeps the warm checkout from the loop's seed

With `LAGRANGE_MIX_WARM_SEED` set, which the `loop_host` role sets to the loop's seed pool (`coding-loop/FR-446`), `lagrange-mix` SHALL make the warm checkout of `deployment/FR-2022` itself on its first use, while this host has room and the sent tree's `mix.lock` is that of its merge base with main: a clone sharing the origin's objects, its `deps` hard-linked and its dependency builds copied from the seed of that `mix.lock`, else fetched. The fill SHALL run beside the command, which takes the first of a free seat and the filled checkout. It SHALL fill a checkout it made again when that `mix.lock` moved, and remove one that no run used for 7 days. It SHALL never fill or remove a checkout a person placed. Neither the fill nor the run SHALL read or write the caller's repository or build through an inherited git or Mix variable.

#### Scenario: the first busy light run makes the checkout {#deployment/FR-12240/S1}
- **GIVEN** no warm checkout, a seed pool, and a caller with `GIT_DIR`, `GIT_INDEX_FILE` and `MIX_BUILD_ROOT` set
- **WHEN** a busy light gate runs through the shim
- **THEN** it says the checkout is being filled, then runs in the new warm checkout whose `deps` came from the seed, and the caller's branch, HEAD and build are as before

#### Scenario: a made checkout follows the mix.lock of main {#deployment/FR-12240/S2}
- **GIVEN** a checkout the shim made, a moved `mix.lock` on main, and no seed of it
- **WHEN** a busy light gate of a tree with the new `mix.lock` runs
- **THEN** the checkout is filled again, its `deps` fetched, and the gate runs there; a seat that frees during a fill takes the gate

#### Scenario: an unused made checkout goes {#deployment/FR-12240/S3}
- **GIVEN** a made checkout last used 9 days ago, one used yesterday, and one a person placed
- **WHEN** the shim runs
- **THEN** only the first is removed
