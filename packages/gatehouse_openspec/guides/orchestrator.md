# Running the orchestrator from a product

The orchestrator is a chat agent that drives a product's coding loop for
you. You write proposals and specs, and answer its questions in your own
language. It approves what needs no person, steers the loop, and turns
every risk it sees into a draft change. This guide takes a product from a
fresh clone to a first chat with it, in Claude Code or Codex.

## 1. What you need

| Tool | Why |
|---|---|
| Elixir and Erlang/OTP, the versions the product's `mix.exs` names | every step is a `mix` task |
| Git, and an SSH key for each loop host | the loop and its hosts |
| PostgreSQL | the loop's own database (`LAGRANGE_LOOP_DATABASE_URL`, default `ecto://localhost/lagrange_loop`) |
| `jq` | the plugin's hooks read their input with it |
| The `openspec` CLI (`npm install -g @fission-ai/openspec`) | `mix openspec.check` validates changes with it |
| Claude Code (`claude`), or Codex | the chat the orchestrator runs in |

Sign Claude Code in once with `claude` and `/login`, or `claude
setup-token`. The loop runs its coders on that sign-in. When you export a
token, export it in the shell. Never type it on a command line, where
every process on the machine can read it:

```bash
export CLAUDE_CODE_OAUTH_TOKEN=...
```

## 2. Clone the product and fetch its dependencies

```bash
git clone git@example.com:you/PRODUCT.git && cd PRODUCT
mix deps.get
mix setup
```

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
adds `gatehouse`, `gatehouse_openspec` and `lagrange_loop`, the `setup`,
`precommit`, `prepush` and `openspec.check` aliases, and a default
`.gatehouse.exs`. `mix setup` links the OpenSpec schemas and the git hooks.
From then on every commit goes through `mix precommit`.

To build on a local Lagrange checkout instead of the pin, set
`LAGRANGE_PATH=/path/to/lagrange` before `mix deps.get`.

Move the pin to a newer Lagrange with `mix lagrange.upgrade REF`.

## 3. Prepare the loop

On the machine that runs the loop (your own, or a loop host):

```bash
mix lagrange.loop setup
```

This creates the loop's database. Then check that the product's
`.gatehouse.exs` lists `Lagrange.Loop.Config` under `extensions:`; its
`loop:` section holds the loop's settings.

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

## 4. Install it into your harness

### Claude Code: the plugin

The Lagrange checkout under `deps/lagrange` is also a Claude Code
marketplace named `gatehouse`. Add it and install the plugin into this
project:

```bash
claude plugin marketplace add ./deps/lagrange --scope project
claude plugin install gatehouse-openspec@gatehouse --scope project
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

Codex runs no plugin, so install the skills and the MCP entry as files:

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
"Use the lagrange-orchestrator skill and orchestrate the loop."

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
| `local only`, no host recorded | answer its host question, or run `mix lagrange.loop hosts add` (step 3) |
| a host `unreachable` or `denied` | check `ssh HOST` by hand; give it the new address |
| `agent CLI not signed in` (loop exit 20) | sign Claude Code in again on the loop's machine (step 1) |
| the MCP tools are missing | `claude mcp list`; in Codex, trust the project and check `.codex/config.toml` |
| a skill seems out of date | `mix gatehouse.openspec.skills --role operator --agents claude,codex --check` |
| a commit refused by the gate | read the failing steps it prints: each names its fix |
