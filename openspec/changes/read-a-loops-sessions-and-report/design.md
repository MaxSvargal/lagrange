## Context

The loop records every turn's stream and usage as run events
(`coding-loop/FR-022`). Nothing prints them in a form a person or an agent
reads quickly, and `pawl`'s report across runs has no successor.

## Decisions

- **A session is read through a digest.** A coder's raw stream is mostly
  tool output; a person or an agent looking for why a task stalled needs
  the failing call, its count and the denial, not the output.
- **No stream storage of the loop's own.** The engine already writes each
  delegated call's stream to `<storage_path>/streams/<stage_id>/<call>-<n>.ndjson`
  when a run sets `capture_raw_stream?` (`run.ex:300`,
  `roles/model/delegated/raw_stream.ex:64`), and sweeps it after seven
  days by default (`workers/raw_capture_sweep_worker.ex:36`). The loop
  sets the flag on every run. Past the sweep the digest reads the
  harness's own session file, which the CLI keeps under the home the
  loop gives it (`CLAUDE_CONFIG_DIR`, `cli/env.ex:339-340`); past both it
  says the stream is gone and shows what the run events hold. The owner's
  review cut the earlier plan to store every turn's stream in the loop's
  database.
- **The report reads run events only.** Repairs, restarts, reviewer
  rounds, denials, tokens, cache-read tokens, cost and archives are
  already events (`coding-loop/FR-022`, `coding-loop/FR-034`), so the
  report adds no table and agrees with `status`; a number from turns that
  reported no usage is marked incomplete. Run events are not swept, so
  the report outlives the streams.

## Reuse record

- The run events of `coding-loop/FR-022` and the turn streams
  `Cli.Events` already parses.
- The engine's raw capture and its sweep, and the harness's session
  files.
- The MCP server of `drive-a-loop-from-a-chat-within-limits` for the
  digest tool.

## Risks / Trade-offs

- **A digest of an old turn may be thin.** Past the seven-day sweep the
  digest depends on the harness's session file, which the harness may
  remove on its own schedule; then only the run events remain. A product
  that needs older digests raises the sweep's `retention_days` for its
  deployment.

## Enforcement

S1 of `coding-loop/FR-023` bounds the digest's size by the count of calls,
not their output.

## Open Questions

None.
