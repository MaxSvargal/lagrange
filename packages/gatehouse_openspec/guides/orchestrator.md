# Running the orchestrator from a product

The orchestrator is a chat agent that drives a product's coding loop for
you. You write proposals and specs, and answer its questions in your own
language. It approves what needs no person, steers the loop, and turns
every risk it sees into a draft change. This guide takes a product from a
fresh clone to a first chat with it, in Claude Code or Codex.

## 1. What you need

| Tool | Why |
|---|---|
| [mise](https://mise.jdx.dev/getting-started.html) | installs the toolchain the product pins: Erlang/OTP, Elixir, node, `jq` and the `openspec` CLI |
| Docker | runs the loop's own Postgres, and the product's compose services |
| Git, and an SSH key for each loop host | the checkout and the loop's hosts |
| Claude Code (`claude`), or Codex | the chat the orchestrator runs in |

Setup names the install of each one that is missing.

## 2. Set up the product in one command

```bash
git clone git@example.com:you/PRODUCT.git && cd PRODUCT
mise run setup
```

`mise run setup` runs `mise install`, then `mix setup`. `mix setup` fetches
the dependencies and then runs one checked step per line:

| Step | What it does |
|---|---|
| `services` | starts the product's database server from its compose file, when nothing answers |
| `database` | creates and migrates the product's database |
| `loop` | starts the loop's own Postgres and migrates the loop's database (step 3) |
| `schemas`, `hooks` | link the OpenSpec schemas and the git hooks; from then on every commit goes through `mix precommit` |
| `harnesses` | installs the orchestrator into each harness on `PATH` (step 4) |
| `preflight` | names every input the gate still lacks, with its fix |

Each step prints `ok`, `skipped` or `failed`. A failed step names its fix,
and the next step still runs, so one run shows every gap. Fix them and run
`mix setup` again: a step that is already done changes nothing.

A product names Lagrange once, as a git pin, and takes its packages from
that checkout by path:

```elixir
defp deps do
  [
    {:lagrange, lagrange_source(git: "https://github.com/GravitinoUp/lagrange.git", ref: "SHA")},
    {:gatehouse_openspec, path: "deps/lagrange/packages/gatehouse_openspec", only: [:dev, :test], runtime: false},
    {:lagrange_loop, path: "deps/lagrange/packages/lagrange_loop", only: [:dev, :test], runtime: false}
    # ...
  ]
end
```

If the product does not have these yet, `mix igniter.install lagrange_gen`
adds:

- `gatehouse`, `gatehouse_openspec` and `lagrange_loop`;
- the `setup`, `precommit`, `prepush` and `openspec.check` aliases;
- a default `.gatehouse.exs`;
- a `mise.toml` with the toolchain pins of the resolved Lagrange and the
  `setup` task. A tool the product pins itself stays.

To build on a local Lagrange checkout instead of the pin, set
`LAGRANGE_PATH=/path/to/lagrange` before `mise run setup`.

Move the pin to a newer Lagrange with `mix lagrange.upgrade REF`. It also
moves the pins of `mise.toml`.

## 3. The loop

The `loop` step of setup runs `mix lagrange.loop setup`, which prepares the
loop's database on this machine. The loop takes the first database that
applies:

| Source | Used when |
|---|---|
| `LAGRANGE_LOOP_DATABASE_URL` | set |
| the host profile's `database:` | on a loop host |
| `ecto://localhost/lagrange_loop` | that database already exists: the runs it holds are kept, and setup names it |
| the loop's own Postgres | otherwise |

The loop's own Postgres is one Docker container per machine, shared by every
product: compose project `lagrange-loop`, on `127.0.0.1:54329`, with its data
in the volume `lagrange-loop-pg18`. When that port is taken, set
`LAGRANGE_LOOP_DB_PORT` to a free one. Check that the product's
`.gatehouse.exs` lists `Lagrange.Loop.Config` under `extensions:`; its
`loop:` section holds the loop's settings.

The loop runs its coders on your Claude Code sign-in. You need it only to run
the loop on this machine, not to chat with the orchestrator. Sign in once with
`claude` and `/login`, or `claude setup-token`. When you export a token,
export it in the shell. Never type it on a command line, where every process
on the machine can read it:

```bash
export CLAUDE_CODE_OAUTH_TOKEN=...
```

A loop host is a machine that runs the loop for this product over SSH. You
record each one on your machine, outside the repository:

```bash
mix lagrange.loop hosts add NAME SSH_TARGET --dir /srv/PRODUCT --default
mix lagrange.loop hosts check
```

`SSH_TARGET` is an alias from `~/.ssh/config` or `user@host`. It never
holds a password. The list lives in `~/.config/lagrange/hosts.json`, keyed
by the product's origin URL. `hosts check` reports what each host can do.
A host that reports `no_loop` needs `mix lagrange.host.playbook` to set it up.

You can skip hosts. With none, the orchestrator runs the loop's commands
in this checkout. Without the loop installed, it runs changes as parallel
lanes itself.

## 4. The harness

The `harnesses` step of setup installs the orchestrator into each harness
it finds on `PATH`, and writes no tracked file. Set
`LAGRANGE_SETUP_HARNESSES=claude`, `codex` or `claude,codex` to choose, or
`none` to skip the step. Run it alone with `mix gatehouse.openspec.harnesses`.

### Claude Code: the plugin

The Lagrange checkout under `deps/lagrange` is also a Claude Code
marketplace named `gatehouse`. Setup adds it and installs the plugin at
local scope, which is what these two commands do by hand:

```bash
claude plugin marketplace add ./deps/lagrange --scope local
claude plugin install gatehouse-openspec@gatehouse --scope local
```

The plugin brings:

- the skills: `lagrange-orchestrator`, `lagrange-reviewer`,
  `lagrange-lane-protocol` and the OpenSpec workflow skills;
- the `lagrange-orchestrator` agent;
- the hooks: the commit gate, formatting and the scoped tests on edit, and
  a session start that prepares the checkout and, for an orchestrator
  session, the opening in `_build/lagrange_opening.json`.

Then connect the loop's MCP server. For a loop on this machine:

```bash
claude mcp add lagrange-loop -- mix lagrange.loop mcp
```

For a loop host:

```bash
claude mcp add lagrange-loop -- ssh HOST 'cd /srv/PRODUCT && mix lagrange.loop mcp'
```

If you run Claude Code with no plugin, install the same skills as files
with `mix gatehouse.openspec.skills --role operator --agents claude`. This
also writes the `lagrange-loop` entry of `.mcp.json`. Both stay out of git.

### Codex

Codex runs no plugin, so setup installs the skills and the MCP entry as
files, as this command does:

```bash
mix gatehouse.openspec.skills --role operator --agents codex
```

This writes the skills under `.agents/skills/`, and `.codex/config.toml`
with the `lagrange-loop` server when that file is missing. Everything it
writes is listed in `.git/info/exclude`, so it stays out of git.

- Codex reads `.codex/config.toml` only in a project you have trusted:
  trust the product's directory when Codex asks.
- For a loop host, change the server's command in `.codex/config.toml` to
  `ssh` with the args `["HOST", "cd /srv/PRODUCT && mix lagrange.loop mcp"]`.
- `codex exec`, which runs with no one there to approve, calls the
  server's tools only with these two settings:
  `-c approval_policy="never"` and
  `-c mcp_servers.lagrange-loop.default_tools_approval_mode="approve"`.

Run `mix gatehouse.openspec.skills --role operator --agents codex --check`
after a Lagrange upgrade: it names every skill file that has fallen
behind. Run it again without `--check` to update them.

## 5. Start the orchestrator in a chat

### Claude Code

Start a session as the plugin's orchestrator agent, in the product's
directory:

```bash
claude --agent gatehouse-openspec:lagrange-orchestrator
```

Then write your name and what you want, in any language:

```text
I am NAME. Orchestrate the loop.
```

In a session that is already running, ask for the skill instead:
"Use the gatehouse-openspec:lagrange-orchestrator skill and orchestrate the loop."

### Codex

Set the role, so the loop and the hooks treat the session as the
orchestrator, and ask for the skill by name in the first message:

```bash
LAGRANGE_ROLE=orchestrator codex
```

```text
Use the lagrange-orchestrator skill. I am NAME. Orchestrate the loop.
```

### The first answer

The first message is the opening:

- **The first time you talk to it in this repository:** an introduction.
  Who it is, which hosts it drives, what you decide and what it decides
  alone, and how to talk to it.
- **When you return:** your first open item within the first five lines.
  Then what changed since your last act, and three parts: **Add** (new
  work), **Finish** (the three oldest unfinished items) and **Decide** (a
  numbered batch of questions).

It always writes to you in your language. Everything it writes into the
repository is in English.

## 6. Talking to it

| You write | It does |
|---|---|
| `1b, 2a` or `all as recommended` | answers the numbered questions of the last batch |
| `approve CHANGE` | approves the change in your name |
| `new: TEXT` | writes a draft change from your words and asks you to approve it |
| `pause` / `stop` | holds new starts / stops the running loop units; commits stay |
| `why did you ...` | answers from its recorded decisions and the loop's log |
| `show the full picture` | prints the whole opening: hosts, metrics, observations, proposals |
| `help` | shows the operator card |

Any other message is an answer, a steering instruction, new work or a
question. It acts on every one.

Some acts stay yours, and it relays them only on your explicit words:

- `accept` or `reject` of a landed change;
- lifting the breaker or a budget hold;
- spending past the budget;
- pushing, and deploying to production.

The full card is `references/operator.md` of the skill.

## 7. Handing off to a fresh session

A long chat fills its context. The orchestrator checks this at the end of
every turn. When it is time, it writes a hand-off and ends its last
message with a `resume:` line. Start a new session as in step 5 and paste
that line: the new session reads the same brief and picks up where the
old one stopped. The loop keeps running in between.

## 8. When something is wrong

| You see | Do |
|---|---|
| `docker` is not on PATH | install Docker, or set `LAGRANGE_LOOP_DATABASE_URL` to a Postgres server (step 3) |
| the loop's Postgres cannot bind 54329 | set `LAGRANGE_LOOP_DB_PORT` to a free port and run `mix setup` again |
| `local only`, no host recorded | answer its host question, or run `mix lagrange.loop hosts add` (step 3) |
| a host `unreachable` or `denied` | check `ssh HOST` by hand; give it the new address |
| `agent CLI not signed in` (loop exit 20) | sign Claude Code in again on the loop's machine (step 3) |
| the MCP tools are missing | `claude mcp list`; in Codex, trust the project and check `.codex/config.toml` |
| a skill seems out of date | `mix gatehouse.openspec.skills --role operator --agents claude,codex --check` |
| a commit refused by the gate | read the failing steps it prints: each names its fix |
