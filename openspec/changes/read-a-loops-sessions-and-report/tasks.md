## 1. Reading

- [ ] 1.1 Set `capture_raw_stream?` on every run the loop starts, and add `mix lagrange.loop transcript` with `--task`, `--full` and `--search` reading the engine's capture, then the harness's session file, then the run events, and its MCP tool; verify `coding-loop/FR-023/S1`, `S2` and `S3`; oracle: a digest that prints each tool result in full grows with S1's output, and reading only the capture fails S3's first turn.
- [ ] 1.2 Add `mix lagrange.loop report`; verify `coding-loop/FR-024/S1`; oracle: counting a parked task's repairs as a converged task's changes S1's repairs per converged task, and dropping cache-read tokens from the sum understates S1's tokens.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate read-a-loops-sessions-and-report --strict`.
