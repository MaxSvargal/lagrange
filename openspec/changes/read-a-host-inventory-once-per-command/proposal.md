## Why

One `mix host.*` command reads the same inventory and the same role defaults many times, through six entry points that each parse the file again. `LagrangeHost.Inventory` has six public entry points that each call `inventory_vars/1` or `read/1` on their own: `resolve/3` (`packages/lagrange_host/lib/lagrange_host/inventory.ex:18`), `plays/2` (`:88`), `allocation/3` (`:142`), `loop_rows/2` (`:193`), `loop_var/3` (`:290`) and `value/3` (`:296`). `loop_var/3` and `value/3` are the same function under two names. Each call parses the inventory YAML and globs and parses every `group_vars/{all,loop}/*.yml` beside it (`:301-322`).

Role defaults are parsed by five private readers in three modules, and three of their values are copied as literals:

- `Inventory.reserved_ports/0` (`inventory.ex:160`) and `Inventory.loop_default/1` (`:282`).
- `LoopConnections.default/2` (`loop_connections.ex:116`), called once per budget figure (`:52-64`): up to 8 parses of a role's `defaults/main.yml` in one `check/2`, which runs on every `loop_rows/2`.
- `LoopProbe.loop_default/1` and `role_sysctls/0` (`loop_probe.ex:97-101`).
- Literal copies: `"/srv/git"` at `loop_probe.ex:71` and `@mirror_root` at `fleet.ex:12` (the role holds it at `roles/loop_host/defaults/main.yml:36`), and `@source_file` at `loop_probe.ex:28` (held at `:49`).

A single `mix host.probe` on a loop host with one account reads the inventory at least 8 times: `host!/3` (`loop_probe.ex:60`), `loop_rows/2` (`:45`), five `loop_var/3` calls (`:68-76`), and one more `resolve/3` per account inside `Remote.read` (`packages/lagrange_host/lib/lagrange_host/remote.ex:27`). The same run parses a role's defaults file up to 11 times.

## What Changes

- `LagrangeHost.Inventory.load/2` reads the inventory and its `group_vars` once into a `%LagrangeHost.Inventory{}`. `Inventory.get/2` returns a variable in today's lookup order. `resolve`, `plays`, `allocation` and `loop_rows` gain a form that takes the struct. Their `(config, root, ...)` forms load once and delegate to it.
- `loop_var/3` and `value/3` go. Their 7 callers read through `get/2` on an inventory loaded once per command.
- `LagrangeHost.RoleDefaults.fetch!/2` is the one reader of a role's `defaults/main.yml`; a caller that needs several values of one role reads its map once with `RoleDefaults.read/1`. The five private readers and the three copied values go.
- `mix host.probe` and `mix host.converge` load the inventory once and pass it down.

## Non-Goals

- Changing the lookup order. Today the first source that holds a name wins: the inventory file's `all.vars`, then `loop.vars`, then `group_vars/all`, then `group_vars/loop` (`inventory.ex:299-322`). That is the reverse of Ansible's own precedence. Fixing it changes behaviour and needs its own change, with a precedence test.
- Reading `host_vars/` or `group_vars/platform`, which no reader reads today.
- Merging `LoopRows`' own reserved-port list with the `platform` role's. They disagree on 9443, 22, 3900 and 4000 (`loop_rows.ex:28`, `roles/platform/defaults/main.yml:13-24`), and merging them changes which rows are refused.
- The fleet file (`describe-the-host-fleet-in-one-file`) and role defaults owned by more than one role (`give-the-host-facts-one-home`).

## Impact

- `packages/lagrange_host`: `inventory.ex`, `loop_connections.ex`, `loop_probe.ex`, `fleet.ex`, `remote.ex`, a new `role_defaults.ex`, and `mix/tasks/host.converge.ex` and `host.probe.ex`.
- `api.snapshot` of `lagrange_host` lists no function today, and the moved functions are `@doc false` or private, so no public surface changes.
- No role, template or playbook changes.
