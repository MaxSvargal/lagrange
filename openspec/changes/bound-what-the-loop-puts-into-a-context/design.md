## Context

See proposal.md, Evidence. Read on base `23c298a480`: `Lagrange.Loop.Orchestrator.capped/3` drops rows of sections that name a command and keeps the others whole; `Lagrange.Loop.Mcp` hands a command's output on as it is; `Lagrange.Loop.Prompt.text/3` cuts a text at a byte and is unfit for a report, whose last sections it would drop.

## Decisions

- D1. One module, `Lagrange.Loop.Bounded`, fits groups of rows into a budget. Each group first gets room for its count and command, then the groups take one row each in turn, so no long group starves another. The brief, `status` and the MCP answers use it.
- D2. The bound is a constant, not a setting: 16,384 bytes, as `inbox_max_bytes` of `coding-loop/FR-425`. The brief keeps its own `brief_bytes`.
- D3. The brief's rows that wait on someone get half of the room the titles and counts leave, or more when the other sections need less. A section under its even share is printed whole, so a short brief reads as before.
- D4. The order of the waiting groups: an idle host (`coding-loop/FR-435`), what a person is asked, the critical alerts, the asks of the others, the rest, the expired holds. Rows and order come from stored values only, so two runs print the same bytes.
- D5. A text over the bound keeps rows from both ends of each section, because a log's last lines and an exit status matter as much as its first. A JSON answer stays JSON: the small members are kept, the others are counted under `bounded`.
- D6. The bound sits in the MCP server, after both the local and the SSH call, so a host on an older platform is bounded too.
- D7. Only `finish:` items close with an archived change. An item of another class, such as a red main, may name an archived change and still wait.

## Risks

- A person who reads `status` in a shell now sees at most 16 KB; the first line names `status --json` and each cut section its `--section` command.
- A script that parses the text of `status` instead of `--json` can miss rows. None was found in this repository.
