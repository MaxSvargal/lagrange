## Why

A fresh clone of a product on Lagrange takes a person through eight manual steps before the first chat with the orchestrator. They install Erlang, Elixir, node, `jq` and the `openspec` CLI by hand, start a Postgres for the loop, and run `mix deps.get`, `mix setup`, `mix lagrange.loop setup` and the harness install one by one (`packages/gatehouse_openspec/guides/orchestrator.md`, steps 1 to 4). Lagrange already pins its toolchain in `mise.toml` (`deployment/FR-004`) and the gate already names each missing input (`Gatehouse.Preflight`, `testing/FR-1236`), but a product inherits neither. The loop keeps its runs in its own Postgres tables (`packages/lagrange_loop/lib/lagrange/loop/repo.ex:31`), yet on a workstation it expects someone else's server at `ecto://localhost/lagrange_loop`.

## Evidence

- 2026-11-23, the operator, reading the guide: "Automate! Install automatically on setup." and, on the loop's database, "separate and move it to lagrange side, it already has own pg and tables".
- `mix lagrange_gen.install` writes a `setup` alias of `deps.get`, `gatehouse.openspec.schemas` and `gatehouse.githooks` only (`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex:28`, `:124`); a generated product has no `mise.toml`.
- `mix lagrange.loop setup` creates the database and migrates it, and fails with "could not create the loop's database" when no server answers (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1578`).
- The plugin's hooks read their input with `jq` (`packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh`); the framework's `mise.toml` does not pin it.

## What Changes

- A product declares its toolchain in a `mise.toml`, written from the resolved Lagrange's pins, with a `setup` task, so `mise run setup` takes a fresh clone to a working checkout (`platform/FR-335`).
- `mix setup` prepares everything the product declares: deps, its compose services, its database, the loop, the schemas, the git hooks and the harnesses. It can be run again safely and ends with one line per remaining gap (`platform/FR-336`).
- The loop runs on a Postgres of its own that Lagrange ships, started by `mix lagrange.loop setup` on a workstation; a product's compose file no longer carries it (`coding-loop/FR-758`).
- Setup installs the orchestrator into each harness it finds: the plugin for Claude Code, the skills and MCP entry for Codex (`coding-loop/FR-759`).
- The operator's guide shrinks to `mise run setup` and the first chat; the agent sign-in moves to the loop's step as optional.

## Non-Goals

- Installing Docker, mise, git or a harness: each needs the person's admin rights or sign-in. Setup names the install for each one that is missing.
- Loop hosts: they keep the Postgres their converge installs and the database their host profile names (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2:4`).
- A dev container: a later option, built on the same `mise.toml`.

## Impact

- `mise.toml` (adds `jq`).
- `packages/lagrange_gen`: install and new write `mise.toml`, `setup` task; upgrade moves its pins.
- `packages/lagrange_loop`: ships a compose file; setup starts it.
- `packages/gatehouse_openspec`: the harness step and the guide.

## Consumers

- Axonn, on a new developer's machine: `git clone`, `mise run setup`, then `claude --agent gatehouse-openspec:lagrange-orchestrator` (`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex`).
  Cost: a `mise.toml` in the product; one Docker container for the loop's Postgres on the workstation.
  Escape hatch: set `LAGRANGE_LOOP_DATABASE_URL` to any server; skip the harness step with `LAGRANGE_SETUP_HARNESSES=none`.
- Reelsberry, on the same machine: the same command reuses the loop's running Postgres; only its own deps, database and hooks are prepared (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`).
  Cost: none beyond its own deps and build.
  Escape hatch: the steps stay separate commands (`mix lagrange.loop setup`, `mix gatehouse.openspec.skills`).

## Open Questions

- A workstation whose loop already keeps runs in `ecto://localhost/lagrange_loop`: keep reading that database, as D3 proposes, or copy it into the loop's own Postgres once with a `mix lagrange.loop db move`?
- The loop's Postgres port: D2 proposes `127.0.0.1:54329`, chosen to clear a product's own 5432. Is another port already taken on the team's machines?
