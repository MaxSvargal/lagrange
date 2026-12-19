## Context

The orchestrator chat runs on a workstation; the loop and `brief --orchestrator` run on the loop host, over ssh or a remote MCP server. The plugin's hooks run on the workstation and key on a client file under the workstation checkout's git common directory, which only `brief` writes. So the hooks never saw a client, and after a compaction nothing restored the skill.

## Decisions

- The hook writes the client file itself, in the same format (`ClientHandoff.started_at/2` reads an ISO 8601 time), on the two acts that make a session an orchestrator: loading the skill and starting as the plugin's agent. The Stop hook and the hand-off triggers then work unchanged.
- The re-orientation is added on every compaction, with no setting and no once-marker: each compaction cuts the skill again. It comes before the hand-off trigger, which keeps its meaning.
- Without the exported settings file the hook runs with every trigger off, instead of exiting.
- The operator install writes the plugin's enable as one more recorded JSON entry: `Store` keys `<file>#<section>/<name>` besides `<file>#<server>` (`mcpServers`), so check, uninstall and the exclude block cover it.
- The loop host comes from `Gatehouse.Estate.locate/1`: the repository's `host`, `loop_owner@address`, checkout `~/loops/REPO` (the loop host role's default). Found as the host copy, the checkout is on the host, so the entry stays local.

## Risks / Trade-offs

- A session that loads the skill only to read it becomes a client until it hands off; the cost is the Stop hook's inbox-wait prompt.
- A loop checkout away from `~/loops/REPO` needs the entry by hand (`claude mcp add`); the install then reports it as foreign and leaves it.

## Forward review

### Related changes

- Extends `coding-loop/FR-198` (the hand-off hook) and `coding-loop/FR-756` (the Stop hook); reuses `coding-loop/FR-131` and `coding-loop/FR-383` (the operator install) and `deployment/FR-492` (the estate lookup).

### Options

Two-way door: the client file and the two settings entries are local files the install records and removes.

### Load and time budget

One `jq` and one `git rev-parse` per tool call, as today; the registration adds one file write per session.

### Complexity

O(1) per hook call; the install adds one target per run.

### Resource bounds

One client file per orchestrator session, removed at hand-off as today.

### Recursion and re-entry

A second registration keeps the file; a second install writes nothing.

### Failure and degraded mode

A missing `jq`, git or writable directory leaves the hook silent and exiting 0; an unreadable estate gives the local entry.

### Security and tenancy

The ssh entry names a host and user from the estate, never a key or password; the estate refuses credentials.

### Public interface

`Gatehouse.OpenSpec.SkillsInstall.loop_host/1` and the run option `:host`; the hook's additional context text.

### Observability

The install prints each written, updated or removed key; the hook's text appears in the session.

### Second and third step

The Stop hook's inbox command may name the host's MCP tool once the inbox wait has one.
