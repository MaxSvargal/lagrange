defmodule Lagrange.Promoted.RunTheEngineWithoutTheBuilder.PortsTest do
  @moduledoc """
  Promoted out of the archived change run-the-engine-without-the-builder.

  `platform/FR-053` -- the engine's ports run over the platform in a product
  with no builder: with no hooks every hosting call answers, and a product's
  own hooks take the calls.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Platform.Ports.Tenants
  alias Lagrange.Platform.Ports.Workspace

  defmodule Hosting do
    @moduledoc false
    def create_project(tenant_id, name, _opts), do: {:ok, %{tenant_id: tenant_id, name: name}}
  end

  defmodule RunFailure do
    @moduledoc false
    def notify(failure) do
      send(failure.test, {:notified, failure.run_id})
      {:ok, :queued}
    end
  end

  @tag scenario: "platform/FR-053/S1"
  test "a product with no hosting hook gets answers, not a crash" do
    hooks([])

    assert {:error, :no_hosting} = Workspace.create_project("tenant", "reel", [])
    assert {:ok, []} = Workspace.list_environments([])
    assert {:refuse, reason} = Workspace.decide_host("example.com", 443)
    assert is_binary(reason)
    assert {:error, :no_sandbox} = Workspace.execute_in_sandbox(%{}, "true", [])

    log =
      capture_log(fn ->
        assert {:ok, :unnotified} = Tenants.notify_run_failure(%{run_id: "run-1"})
      end)

    assert log =~ "run-1"
  end

  @tag scenario: "platform/FR-053/S2"
  test "a configured hook answers the engine" do
    hooks(hosting: Hosting, run_failure: RunFailure)

    assert {:ok, %{tenant_id: "tenant", name: "reel"}} =
             Workspace.create_project("tenant", "reel", [])

    assert {:ok, :queued} = Tenants.notify_run_failure(%{run_id: "run-2", test: self()})
    assert_received {:notified, "run-2"}
  end

  defp hooks(hooks) do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine => Keyword.put(Lagrange.Engine.Config.all(), :hooks, hooks)
    })
  end
end
