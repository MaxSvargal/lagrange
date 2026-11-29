## Context

`LagrangeHost.Inventory` answers every `mix host.*` question about the product's Ansible inventory. It grew one entry point per question, and each re-reads the files. The probe, the converge and the fleet tasks also read role defaults directly from `priv/ansible/roles/*/defaults/main.yml`, each with its own private helper.

## Evidence (MEASURED 2026-11-24)

Read at `origin/main` 526adf831 with `git grep` and `sed`.

| What | Where | Count |
|---|---|---|
| Inventory entry points that parse the file and glob `group_vars` | `inventory.ex:18,88,142,193,290,296` through `read/1` (`:30`) and `inventory_vars/1` (`:301-322`) | 6 |
| Two names for one lookup | `loop_var/3` (`:290-292`), `value/3` (`:296-297`) | 2 |
| Callers of those two | `loop_probe.ex:68,70,71,72,76`, `mix/tasks/host.converge.ex:271`, `fleet.ex:37` | 7 |
| `Inventory.resolve/3` call sites in `lib/` | 13 tasks and modules, for example `packages/lagrange_host/lib/lagrange_host/remote.ex:27`, `host.deploy.ex:47,161`, `host.converge.ex:267,298,304` | 13 |
| Private readers of a role's `defaults/main.yml` | `inventory.ex:160-164`, `inventory.ex:282-286`, `loop_connections.ex:116-120`, `loop_probe.ex:97`, `loop_probe.ex:99-101` | 5 |
| Parses of a defaults file in one `LoopConnections.budget/2` | 7 figures (`loop_connections.ex:17-25`, read at `:55`) plus `lagrange_loop_heavy_runs` (`:63-64`) | up to 8 |
| Role values copied as literals | `loop_probe.ex:71` and `fleet.ex:12` ("/srv/git", held at `roles/loop_host/defaults/main.yml:36`), `loop_probe.ex:28` (the source file, held at `:49`) | 3 |
| Inventory parses in one `mix host.probe`, one account | `host!/3` (`loop_probe.ex:60`), `loop_rows/2` (`:45`), five `loop_var/3`, one `resolve/3` per account (`packages/lagrange_host/lib/lagrange_host/remote.ex:27`) | at least 8 |

The lookup order `var/2` implements (`inventory.ex:299`, first match wins over `[all.vars, loop.vars, group_vars/all/*, group_vars/loop/*]`) is the reverse of Ansible's. This change keeps it on purpose: it is a pure refactor, and a test pins the order as it is (task 1.1), so the fix can land later as its own change, with that test changed in the open.

## Goals / Non-Goals

Goals: one parse of the inventory per command, one reader of role defaults, and a stated interface that later changes (the precedence fix, `describe-the-host-fleet-in-one-file`) can build on.

Non-goals: see the proposal. In short, no behaviour change: the same values, the same errors and the same messages.

## Target interface

```elixir
defmodule LagrangeHost.Inventory do
  @enforce_keys [:path]
  defstruct [:path, document: nil, layers: []]

  @type t :: %__MODULE__{
          path: Path.t(),
          document: map() | nil,
          layers: [map()]
        }

  @spec load(LagrangeHost.config(), Path.t()) :: t()
  def load(config, root)

  @spec get(t(), String.t()) :: term()
  def get(inventory, name)

  @spec resolve(t(), LagrangeHost.config(), String.t() | nil) :: {:ok, host()} | {:error, String.t()}
  @spec plays(t(), LagrangeHost.config()) :: {:ok, [:host | :tenant | :loop, ...]} | {:error, String.t()}
  @spec allocation(t(), [Path.t()]) :: {:ok, [LagrangeHost.Allocation.row()]} | {:error, String.t()}
  @spec loop_rows(t()) :: {:ok, LagrangeHost.LoopRows.rows()} | {:error, String.t()}
end

defmodule LagrangeHost.RoleDefaults do
  @spec read(String.t()) :: map()
  def read(role)

  @spec fetch!(String.t(), String.t()) :: term()
  def fetch!(role, name)
end
```

- `document` is the parsed inventory file, or nil when it is unreadable, as `read/1` answers today. `resolve` keeps its error text for a missing or unreadable file.
- `layers` holds the variable maps in today's order. `get/2` is today's `var/2`: the first layer holding the name wins, and a `false` or `nil` value falls through, as now.
- The `(config, root, ...)` forms of `resolve/3`, `plays/2`, `allocation/3` and `loop_rows/2` stay, each `load/2` then the struct form. That leaves the 13 `resolve/3` callers and the tests unchanged.
- `LoopConnections.check/2` and `budget/2` keep taking a lookup function. The caller passes `&Inventory.get(inventory, &1)`, and the role maps are read once per `budget/2` through `RoleDefaults.read/1`.
- `LagrangeHost.RoleDefaults` reads `Path.join(LagrangeHost.package_roles(), role <> "/defaults/main.yml")`, the path every current reader uses. It holds no cache: a caller that needs several values reads the map once. A cache would be a new behaviour for tests that write fixture roles.

## Decisions

- **D1. A struct, not a cache.** Threading one loaded value through a command is explicit and testable. A process-wide cache of the inventory would hide which file a command read, and the tests write fixture inventories per case.
- **D2. Keep both arities during this change.** The struct forms are what the probe and the converge use. The `(config, root)` forms stay for the 13 single-question callers, so the diff stays in one lane.
- **D3. Keep today's order and say so.** A pinned-order test first, then the move. Reversing the order is a follow-up that changes this test on purpose.

## Reuse record

- `YamlElixir.read_from_file/1`, used today: kept as the only parser.
- `LagrangeHost.Fleet.read/1` (`fleet.ex:71`) reads a different file, the fleet file, and is left alone.
- `LagrangeHost.Proxy` reads an env file, not YAML: not a candidate.
- Ansible's own `ansible-inventory --list` would answer precedence correctly but needs a Python subprocess per command. That is slower and is the precedence fix's question, not this change's.

## Risks

- A caller that relied on a second read seeing a file written in between. `git grep -n 'File.write' packages/lagrange_host/lib` names the playbook, `allocation.yml` and `extensions.yml`. The last two sit under `group_vars/all` and can be inventory sources, so see the next point.
- `Playbook` writes `extensions.yml` and `allocation.yml` beside the playbook (`playbook.ex:206`, `:357`). When the inventory sits in the same directory, `inventory_vars/1` reads those files today. In `mix host.converge` every inventory read (`limit`, `allocation`, `fleet_args`, `admin_verified`, `plays`; `host.converge.ex:84-128`) happens before `LagrangeHost.converge/3` derives and writes. So one struct loaded at `:84` sees what the reads see today. Task 2.2's oracle checks this.
