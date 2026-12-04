## Context

The pieces exist apart:

- Lagrange's `mise.toml` pins Erlang, Elixir, node and the `openspec` CLI (`deployment/FR-004`), and a loop host installs from the same file (`packages/lagrange_host/lib/lagrange_host/loop_pins.ex`).
- `Gatehouse.Preflight` names each missing input and its repair command (`testing/FR-1236`).
- `mix lagrange.db.preflight` can start a product's compose Postgres on request (`platform/FR-047`).
- `mix gatehouse.openspec.skills` installs the skills and the MCP entry per harness (`coding-loop/FR-128` to `FR-130`).

Nothing runs them in order from a fresh clone, and the loop's database depends on a server the product or the person provides.

## Goals / Non-Goals

**Goals:**
- One command, `mise run setup`, from a fresh clone to a working checkout and a ready orchestrator.
- The same command, run again, changes nothing and reports what is still missing.
- The loop's database belongs to the loop, not to the product.

**Non-Goals:** the proposal's.

## Decisions

### D1. mise is the outer layer, `mix setup` the inner one

`mix` cannot run before Elixir is installed, so the first layer is mise:

```toml
[tasks.setup]
run = ["mise install", "mix setup"]
```

The product's `[tools]` table is written from the resolved Lagrange's `mise.toml`, the one source of the pins. `mix lagrange.upgrade` moves them with the pin. A tool the product adds itself stays.

`jq` joins the framework's pins (`jq = "1.8.1"`, through mise's aqua backend), so the hooks find it without a system package.

Alternatives rejected:
- A shell script that calls brew or apt: it differs per operating system and needs admin rights.
- A Makefile: it adds a tool without removing one.

### D2. The loop ships its own Postgres

`packages/lagrange_loop/priv/compose.yaml` holds one service:

- `postgres:17`;
- bound to `127.0.0.1:54329`;
- a named volume `lagrange-loop-data`;
- run under the compose project `lagrange-loop`.

It is one instance per machine, shared by every product: the loop's tables already key each run by its repository. `mix lagrange.loop setup` runs `docker compose -p lagrange-loop -f <priv>/compose.yaml up -d --wait`, then creates and migrates the database as it does today. A product's compose file carries only the product's own services.

### D3. Which database the loop uses

The first that applies:

| Source | Used when |
|---|---|
| `LAGRANGE_LOOP_DATABASE_URL` | set |
| the host profile's `database:` | a loop host |
| `ecto://localhost/lagrange_loop` | that database already exists and answers: the workstation's runs are kept, and setup says so once |
| the loop's own Postgres (D2) | otherwise |

Every loop command resolves it through one function, so `setup`, `run` and the MCP server never disagree. No person's runs are lost by the move.

### D4. `mix setup` is a list of checked steps

Each step checks first and acts only on a gap. A failed step is reported and the next one still runs, so one run shows every gap. The run then exits non-zero naming each one. The steps:

1. `deps.get`;
2. the product's compose services (`:dev_compose`), `up -d --wait`;
3. `ecto.setup` for each repo the product configures;
4. `lagrange.loop setup` when the product depends on `lagrange_loop`;
5. `gatehouse.openspec.schemas` and `gatehouse.githooks`;
6. the harness step (D5);
7. `Gatehouse.Preflight`, one line per remaining gap.

### D5. The harness step installs what it finds

For each harness on `PATH`:

- `claude`: `claude plugin marketplace add ./deps/lagrange --scope local` and `claude plugin install gatehouse-openspec@gatehouse --scope local`. Local scope writes no tracked file.
- `codex`: `mix gatehouse.openspec.skills --role operator --agents codex`.

A harness that is not installed is skipped and named. `LAGRANGE_SETUP_HARNESSES` lists the harnesses to install, or `none` for no harness.

## Risks / Trade-offs

- [Docker is missing] -> step 4 names the install and the `LAGRANGE_LOOP_DATABASE_URL` escape. Every other step still runs.
- [Port 54329 is taken] -> `up` fails with the port, and setup names `LAGRANGE_LOOP_DB_PORT`.
- [The plugin's marketplace path moves with the pin] -> the marketplace is the checkout at `deps/lagrange`, so a `mix lagrange.upgrade` updates it in place.

## Forward review

### Related changes

- Extends `add-a-product-to-a-loop-host` (`deployment/FR-450`) to workstations; hosts keep its path.
- Uses `coding-loop/FR-128` to `FR-130` (skill install) and `platform/FR-047` (the database preflight).

### Options

Two-way door: a `mise.toml`, a compose file, a setup alias and a database default. Each step stays a separate command, and the database URL overrides the default.

### Load and time budget

- A warm second run: under 15 s, mostly `deps.get` and the preflight.
- A cold run: dominated by `mise install` and the first compile, both outside Lagrange's control.

### Complexity

Seven steps, each O(1) checks.

### Resource bounds

- One Postgres container per machine, for the loop.
- One named volume, which grows with the loop's events.

### Recursion and re-entry

`mix setup` calls `mix lagrange.loop setup` and `mix gatehouse.openspec.skills`; neither calls `setup` back.

### Failure and degraded mode

A step that fails is named with its fix, and the next step runs. With no Docker the loop falls back to D3's sources; with none of them, it reports and setup exits non-zero.

### Security and tenancy

- The loop's Postgres listens on loopback only.
- Its password is local to the compose file and the default URL, and is never a product secret.
- No credential is written by setup; the agent sign-in stays the person's (`claude /login`).

### Public interface

- `mise run setup`.
- `mix setup`'s steps.
- `LAGRANGE_SETUP_HARNESSES`.
- `LAGRANGE_LOOP_DB_PORT`.
- `packages/lagrange_loop/priv/compose.yaml`.
- The default of `LAGRANGE_LOOP_DATABASE_URL` (D3).

### Observability

Setup prints one line per step with `ok`, `done`, `skipped` or `failed`, and the preflight's gap lines last.

### Second and third step

- A dev container built on the same `mise.toml`.
- `mix lagrange.loop db move` for a workstation that wants its old runs in the loop's own Postgres.

### Grounding

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1578` (setup today).
- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex:124` (the setup alias).
- `packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex` (compose autostart).
- `mise.toml` (the pins).
