defmodule Lagrange.Engine.NulSafeStoragePropertyTest do
  @moduledoc "Any nested payload holding NUL reads back with only the NULs replaced (`engine/FR-550`)."
  use Lagrange.Engine.Test.DataCase, async: true
  use ExUnitProperties

  import Lagrange.TestKit.Context, only: [scope_for: 1]
  import Lagrange.Engine.Test.SharedHelpers, only: [reload: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @tag scenario: "engine/FR-550/S3"
  property "a nested payload reads back with each NUL replaced and nothing else changed" do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.project(owner_ref: tenant.id, name: "nul-prop-#{uid()}")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "t-#{uid()}"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          starting_stage: :shout,
          instruction: "a settings screen",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    check all(payload <- payload(), max_runs: 50) do
      event =
        Engine.emit_run_event!(%{run_id: run.id, kind: :plan, payload: payload}, scope: scope)

      assert reload(event).payload == expected(payload)
    end
  end

  defp payload, do: StreamData.map_of(text(), tree(), max_length: 4)

  defp tree do
    StreamData.tree(text(), fn child ->
      StreamData.one_of([
        StreamData.list_of(child, max_length: 3),
        StreamData.map_of(text(), child, max_length: 3)
      ])
    end)
  end

  defp text do
    StreamData.list_of(
      StreamData.one_of([StreamData.constant(<<0>>), StreamData.string(:alphanumeric)]),
      max_length: 4
    )
    |> StreamData.map(&Enum.join/1)
  end

  defp expected(value) when is_binary(value), do: String.replace(value, <<0>>, "\uFFFD")
  defp expected(value) when is_list(value), do: Enum.map(value, &expected/1)

  defp expected(value) when is_map(value),
    do: Map.new(value, fn {k, v} -> {expected(k), expected(v)} end)

  defp uid, do: System.unique_integer([:positive])
end
