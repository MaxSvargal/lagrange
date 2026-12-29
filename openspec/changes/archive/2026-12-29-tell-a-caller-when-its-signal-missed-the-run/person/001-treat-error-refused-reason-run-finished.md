Recommended: the Axonn owner makes this edit in Axonn's next change; nothing in Lagrange waits on it.
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# treat `{:error, %Refused{reason: :run_finished}}` as normal in `apps/axonn/lib/axonn/design/request.ex:190-199`, and point `AxonnWeb.Api.Refusal` at `Lagrange.Engine.Port.AgentRuns.Refused`. Verify with Axonn's own suite and `mix lagrange.canary`.

Task 2.2 of tasks.md.
