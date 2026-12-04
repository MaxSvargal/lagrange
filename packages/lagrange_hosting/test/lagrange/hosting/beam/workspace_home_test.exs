defmodule Lagrange.Hosting.Beam.WorkspaceHomeTest do
  @moduledoc "A workspace has one home gateway at a time (`sandbox/FR-1558`)."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.WorkspaceHome

  defp gateway(target) do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: "gw-#{System.unique_integer([:positive])}",
        launch_target: target,
        max_sandboxes: 10,
        memory_total_mb: 4096,
        hardening_available: true
      },
      authorize?: false
    )
    |> Ash.create!()
  end

  defp claim(workspace, gateway) do
    WorkspaceHome
    |> Ash.Changeset.for_create(:claim, %{workspace: workspace, gateway_id: gateway.id},
      authorize?: false
    )
    |> Ash.create()
  end

  defp home(workspace) do
    WorkspaceHome
    |> Ash.Query.for_read(:for_workspace, %{workspace: workspace}, authorize?: false)
    |> Ash.read_one!()
  end

  @tag scenario: "sandbox/FR-1558/S3"
  test "a second home for the same workspace is refused and the first stands" do
    first = gateway("acme-gw@10.77.0.2")
    second = gateway("acme-gw@10.77.0.3")
    workspace = "tenant-#{System.unique_integer([:positive])}/project"

    assert {:ok, %WorkspaceHome{state: :home}} = claim(workspace, first)
    assert {:error, %Ash.Error.Invalid{}} = claim(workspace, second)

    assert %WorkspaceHome{gateway_id: gateway_id} = home(workspace)
    assert gateway_id == first.id
  end

  test "a move ends on the new gateway or, aborted, on the old one" do
    first = gateway(nil)
    second = gateway("acme-gw@10.77.0.2")
    workspace = "tenant-#{System.unique_integer([:positive])}/project"
    {:ok, homed} = claim(workspace, first)

    moving = Ash.update!(homed, %{}, action: :begin_move, authorize?: false)
    assert moving.state == :moving

    assert {:error, _} = Ash.update(moving, %{}, action: :begin_move, authorize?: false)

    back = Ash.update!(moving, %{}, action: :abort_move, authorize?: false)
    assert {back.state, back.gateway_id} == {:home, first.id}

    moved =
      back
      |> Ash.update!(%{}, action: :begin_move, authorize?: false)
      |> Ash.update!(%{to_gateway_id: second.id}, action: :finish_move, authorize?: false)

    assert {moved.state, moved.gateway_id} == {:home, second.id}
    assert %DateTime{} = moved.moved_at
  end
end
