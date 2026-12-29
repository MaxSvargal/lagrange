## 1. Carry the signal (`coding-loop/FR-10300` to `coding-loop/FR-10304`)

- [x] 1.1 Count a repeated alert on its open item and key every alert by class and subject (`coding-loop/FR-10300/S1`, `coding-loop/FR-10300/S2`). Verify: `mix test test/carry_the_signal_in_the_orchestrator_inbox_test.exs test/lagrange/loop/health_pass_gate_env_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/store/item.ex:87 -- the second raise adds 0 to seen
      Caught-by: packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs:62 -- two passes with different timings keep one counted item
- [x] 1.2 Give items a severity; `inbox --critical`, the critical wait and the brief's first part (`coding-loop/FR-10301/S1`, `coding-loop/FR-10301/S2`, `coding-loop/FR-10301/S3`). Verify: `mix test test/carry_the_signal_in_the_orchestrator_inbox_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/store/item.ex:16 -- the pin class dropped from the critical keys
      Caught-by: packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs:96 -- flow-stopping classes are critical
- [x] 1.3 Read the estate's `person_delegate` and accept the orchestrator's decisions on the person's items under it (`coding-loop/FR-10302/S1`, `coding-loop/FR-10302/S2`). Verify: `mix test test/carry_the_signal_in_the_orchestrator_inbox_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 30000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex:355 -- delegation reads no grant
      Caught-by: packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs:180 -- under the grant the orchestrator decides the person's item
- [x] 1.4 Expire `wait`, `notice` and `run_ended` items after 48 hours in the health pass (`coding-loop/FR-10303/S1`). Verify: `mix test test/carry_the_signal_in_the_orchestrator_inbox_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 20000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex:25 -- retention raised to 60 hours
      Caught-by: packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs:209 -- items older than 48 h close as expired
- [x] 1.5 Run the MCP server's tools on the host entry over SSH (`coding-loop/FR-10304/S1`, `coding-loop/FR-10304/S2`). Verify: `mix test test/carry_the_signal_in_the_orchestrator_inbox_test.exs test/lagrange/loop/mcp_server_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 30000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/mcp.ex:165 -- no host entry is ever remote
      Caught-by: packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs:319 -- a tool call runs on the host entry over SSH
- [x] 1.6 No `agents-host:build` or `build:` finding where the agents host is itself a check host; the act names the configured check hosts (`coding-loop/FR-1960`, SCR-001). Verify: `mix test test/carry_the_signal_in_the_orchestrator_inbox_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 20000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:31 -- no check host is ever this machine
      Caught-by: packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs:226 -- a build is no finding where this machine is a check host
- [x] 1.7 Each health pass closes as `cleared` the `hold:overdue`, `raised` and `failed` items whose condition is over, never the person's (`coding-loop/FR-10303`, SCR-001). Verify: `mix test test/carry_the_signal_in_the_orchestrator_inbox_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex:117 -- the person's items are cleared too
      Caught-by: packages/lagrange_loop/test/carry_the_signal_in_the_orchestrator_inbox_test.exs:252 -- an item whose condition is over is cleared by the health pass
- [x] 1.8 `host.converge` runs its play with `ANSIBLE_PIPELINING=1` unless the caller sets it (`deployment/FR-9343`). Verify: `mix test test/host_converge_retry_test.exs` in `packages/lagrange_host`. {tier: standard} {tokens: 10000}
      Fault-injection: packages/lagrange_host/lib/lagrange_host.ex:405 -- pipelining left out of the play's environment
      Caught-by: packages/lagrange_host/test/host_converge_retry_test.exs:116 -- the play runs with ssh retries, a connect timeout and pipelining
