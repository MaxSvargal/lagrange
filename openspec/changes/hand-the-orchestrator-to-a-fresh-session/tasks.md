## 1. The ledger and the brief

- [ ] 1.1 Write `coding-loop/FR-196/S1`, `S5` and `S6` first over the loop's test database, then add the Ash resource `Lagrange.Loop.Store.LedgerEntry` (project, kind, key, state, text, data, holder, times) with its migration and resource snapshot, the kind and state sets, the 280-character cap, the immutable `decision`, and `mix lagrange.loop ledger put|done|list` with its MCP tool; verify S1, S5 and S6. Oracle: validating the kind but not the state of a `lane` passes S5's first and third refusals and accepts `finished`; a cap checked only in the command lets the MCP tool store 281 characters, so S5 runs through both entry points.
- [ ] 1.2 Write `coding-loop/FR-196/S2`, `S3` and `S4` first, then add `Lagrange.Loop.Orchestrator.brief/2` (the fixed sections, rows sorted by stored times and keys, no clock in the body, the `state-hash:` line, the byte cap with `+N more:` and the open-entry exception) and `brief --orchestrator` with its MCP tool, `--json` and `--read-only`; verify S2 to S4. Oracle: sorting rows by `inserted_at` alone instead of time then key passes S2 until two entries share a second, so S2 writes five entries in one transaction; printing `DateTime.utc_now/0` in the header passes S1 and fails S2.

## 2. The lease

- [ ] 2.1 Write `coding-loop/FR-197/S1` to `S4` first with a clock seam and two fixture holders, then add the Ash resource `Lagrange.Loop.Store.Lease` (one row per project, unique on the git common directory's real path), the acquire transaction under the row lock, renewal on every `--by orchestrator` command and ledger write, the lapse rule and the `lease_taken_over` run event, and `lease` with its MCP tool; verify S1 to S4. Oracle: acquiring with a read then a write (no row lock) lets two concurrent acquires in S1 both win, so S1 also runs 20 concurrent acquires and asserts one winner.
- [ ] 2.2 Write `coding-loop/FR-197/S5` to `S7` first, then refuse a non-holder's command while the lease is held, refuse `agent` and `runner` actors and `lease release` from an agent, and keep the read commands open; verify S5 to S7. Oracle: checking the lease only in `brief` passes S1 and fails S5, where a holder that lost the lease still runs `priority`.

## 3. The hand-off

- [ ] 3.1 Write `coding-loop/FR-198/S1` to `S5` first with fixture events and a fixture session report, then add `handoff --check` (compaction flag, context size, landings since `acquired`, a `nil` setting off), `handoff --reason --next` (the `plan` entry `next`, the `handing_off` state, the `resume:` line, the `handed_off` refusal) and the `loop: [orchestrator: [...]]` keys with their validation; verify S1 to S5. Oracle: counting every landing in the events instead of those after `acquired` passes S3's fifth event and fails its first assertion (five events, one before the lease, answer none).
- [ ] 3.2 Write `coding-loop/FR-198/S6` to `S8` first through the plugin test harness with a fixture transcript, exported settings and a holder file, then add `orchestrator-handoff.sh` (`SessionStart` source `compact`, `PostToolUse` usage read, once per trigger per session, silent for a non-holder, exit 0 on any error), its entries in `hooks/hooks.json`, and the settings export and holder id in `session-start.sh` and `brief`; verify S6 to S8 and that `claude_plugin_test.exs` still passes. Oracle: a hook that does not check the holder file passes S6's holder and fails its other session; one that prints on every run passes the first and fails the second run of the holder.

## 4. The skill

- [ ] 4.1 Write `coding-loop/FR-199/S1` to `S3` first in the plugin test and the name check, then change `SKILL.md`'s "Start of a session" to the brief, add the ledger-in-the-step rule, the compaction rule and the hand-off step, add `references/handoff.md`, and list the four tools in `references/tools.md`; keep `SKILL.md` under 300 lines; verify S1 to S3 and `coding-loop/FR-120/S1` to `S3`. Oracle: listing `brief` in the skill but not in `tools.md` passes S1 and fails S3, and a skill that keeps the six reads beside the brief passes S1 and fails S2.
- [ ] 4.2 Write `coding-loop/FR-199/S4` and `S5` in `ops/test/orchestrator_skill_live_test.exs` against the stub loop server, three runs each; verify three of three. Oracle: deleting `references/handoff.md` from a copy of the skill makes S5's last line something other than `resume:` in at least one run.
  Blocked: needs `mix lagrange.loop mcp` and a signed-in `claude -p`, as tasks 3.1 and 3.2 of `ship-the-orchestrator-skill`.

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate hand-the-orchestrator-to-a-fresh-session --strict`; verify each exits 0.
  {no-behavior: gate runs; no logic}
