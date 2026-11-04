## Context

The loop records every turn's stream and usage as run events
(`coding-loop/FR-022`). Nothing prints them in a form a person or an agent
reads quickly, and `pawl`'s report across runs has no successor.

## Decisions

- **A session is read through a digest.** A coder's raw stream is mostly
  tool output; a person or an agent looking for why a task stalled needs
  the failing call, its count and the denial, not the output. The digest
  is built from the stream the loop already reads, so no second log is
  kept.
- **The report reads run events only.** Repairs, reviewer rounds,
  denials, tokens and archives are already events, so the report adds no
  table; a number from turns that reported no usage is marked incomplete.

## Reuse record

- The run events of `coding-loop/FR-022` and the turn streams
  `Cli.Events` already parses.
- The MCP server of `drive-a-loop-from-a-chat-within-limits` for the
  digest tool.

## Risks / Trade-offs

- **Stored streams grow.** A coder's stream is kept per turn in the
  loop's database; that size is the price of a digest with no second
  log.

## Enforcement

S1 of `coding-loop/FR-023` bounds the digest's size by the count of calls,
not their output.

## Open Questions

None.
