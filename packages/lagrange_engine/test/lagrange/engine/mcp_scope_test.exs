defmodule Lagrange.Engine.McpScopeTest do
  @moduledoc """
  `engine/FR-555`: an MCP tool a run calls is handed the run's scope, with
  the person the run acts for, so the product's policies decide with them.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  # protects: engine/FR-555 -- a tool a run calls acts as the run's person

  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Mcp
  alias Lagrange.Engine.Test.ActorFlows.Notes
  alias Lagrange.Engine.Tool.Context
  alias Lagrange.Platform.TestSupport.Generators

  defmodule Harness do
    def lookup("run-token"), do: {:ok, Process.get(:mcp_scope_test_grant)}
    def allows?(_grant, _tool), do: true
    def spend("run-token", "whoami"), do: :ok
  end

  defmodule WhoAmI do
    def definition, do: %{"name" => "whoami"}

    def call(_arguments, _grant, opts) do
      actor = opts[:scope] && opts[:scope].actor
      %{"content" => [Mcp.text(if(actor, do: actor.id, else: "nobody"))]}
    end
  end

  defmodule Scope do
    def tools(_grant), do: [Lagrange.Engine.McpScopeTest.WhoAmI]
  end

  @moduletag given: [:tenant]
  setup %{tenant: tenant} do
    Lagrange.Engine.Binding.bind(:harness, Harness)
    LagrangeTestKit.Config.with_config(:lagrange_engine, [{Mcp, scopes: %{capture: Scope}}])

    {user, _password} = Generators.Accounts.user()
    membership = Generators.Accounts.membership(user, tenant)
    {:ok, person} = Lagrange.Scope.for_tenant(tenant, actor: user)
    {:ok, run} = Runner.start(Notes, %{}, scope: person)
    Process.put(:mcp_scope_test_grant, %{scope: :capture, run_id: run.id})
    %{user: user, membership: membership, run: run}
  end

  defp call! do
    body =
      Jason.encode!(%{"id" => 1, "method" => "tools/call", "params" => %{"name" => "whoami"}})

    {200, answer} = Mcp.handle("POST", "run-token", body)
    %{"result" => result} = Jason.decode!(answer)
    result
  end

  @tag subject: "Lagrange.Engine.Mcp/call-hands-run-person"
  test "a tool a run's model calls is handed the run's person", %{user: user} do
    assert %{"content" => [%{"text" => text}]} = call!()
    assert text == user.id
  end

  @tag subject: "Lagrange.Engine.Mcp/run-tool-hands-run-person"
  test "a tool run as a stage body is handed the run's person", %{user: user, run: run} do
    assert {:ok, %{result: %{"content" => [%{"text" => text}]}}} =
             Mcp.run_tool(WhoAmI, %{}, %Context{run_id: run.id, tenant_id: run.tenant_id})

    assert text == user.id
  end

  @tag subject: "Lagrange.Engine.Mcp/call-refused-for-removed-person"
  test "a run whose person was removed gets a failure, not a tool run as nobody", %{
    membership: membership
  } do
    :ok = Lagrange.Accounts.withdraw_membership!(membership, authorize?: false)

    assert %{"isError" => true, "content" => [%{"text" => text}]} = call!()
    assert text =~ "no longer"
  end

  @tag subject: "Lagrange.Engine.Mcp/run-tool-refused-for-removed-person"
  test "a tool stage whose person was removed fails instead of running as nobody", %{
    membership: membership,
    run: run
  } do
    :ok = Lagrange.Accounts.withdraw_membership!(membership, authorize?: false)

    assert {:failed, :tool_failed, %{"isError" => true}} =
             Mcp.run_tool(WhoAmI, %{}, %Context{run_id: run.id, tenant_id: run.tenant_id})
  end
end
