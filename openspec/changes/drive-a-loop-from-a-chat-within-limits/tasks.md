## 1. Remote

- [ ] 1.1 Add `run --detach` and `stop`, with the stop taking effect between steps; verify `coding-loop/FR-008/S1` and `S2`; oracle: a stop that kills the process mid-turn leaves the run unresumable and fails S2.
- [ ] 1.2 Add `mix lagrange.loop mcp` over `Lagrange.Engine.Mcp`, its tools calling the same functions as the commands; verify `coding-loop/FR-009/S1` and `S2`; oracle: naming the product's project MCP settings in the coder's `:mcp_config` lets the coder list the answer tool and fails S2.
- [ ] 1.3 Run `on_wait` with the waiting run as JSON on standard input, logging a failure as a run event; verify `coding-loop/FR-010/S1` and `S2`; oracle: raising on a non-zero exit stops the loop and fails S2.
- [ ] 1.4 Add the inbox to `status`: each waiting run with its reason and evidence path, oldest first, the same reason and evidence in the `on_wait` input; verify `coding-loop/FR-037/S1` and `S2`; oracle: building the `on_wait` input apart from the inbox item drops S1's reason from one of them.

## 2. Limits

- [ ] 2.1 Record the harness's usage-limit and rate-limit `result` events from a real run as fixtures, and classify them in `Cli.Events` as refused for `:quota` and `:rate_limit` with the reset time; verify `model-access/FR-066/S1` and `S2`; check on the recording whether the harness retries a usage limit past `no_output_deadline_ms/0`, and if it does, read the limit from the stream before the deadline; oracle: matching only `API Error: NNN`, as `result_refusal/1` does now, classifies S1 as a success.
- [ ] 2.2 Add holds (target, reason, setter, lift) listed in `status`, and `pause` and `resume` with `LOOP` and `--all`, taking effect between steps like `stop`, keeping the loop's process, and `resume` refusing an agent actor; verify `coding-loop/FR-011/S1` to `S4`; oracle: resuming without reading `GATEHOUSE_ACTOR` lifts S4's pause.
- [ ] 2.3 Add `limits` with the turns-at-once limit, a row of the loop's database checked before a turn starts, counted by the loop itself, not by `concurrent_run_cap`, an Oban queue `limit` or `stage_cap`; verify `coding-loop/FR-012/S1` and `S3`; oracle: checking the limit inside a turn cuts it short and fails S3.
- [ ] 2.4 Turn a `:rate_limit` or `:quota` refusal into a machine-wide hold until the reset time or `limit_wait`, outside the repair bound, then resume the refused session; verify `coding-loop/FR-013/S1`, `S2` and `S3`; oracle: treating the refusal as a failed check spends a repair and fails S1.
- [ ] 2.5 Decide commands one at a time per run in the loop's database, refuse a late answer and a second start, and log each command's source; verify `coding-loop/FR-014/S1` and `S2`; oracle: deciding an answer without the row lock resumes the coder twice and fails S1.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate drive-a-loop-from-a-chat-within-limits --strict`.
