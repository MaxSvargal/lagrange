defmodule Lagrange.Hosting.Promoted.ConcurrentAllocationYieldsDistinctLabelsTest do
  @moduledoc """
  `routing/FR-041/S2`: projects of one name allocating at once all complete,
  each with its own label. `:committing`, because the race it grades needs
  writers on separate connections.
  """
  # Sync: shared_sandbox -- commits past the sandbox, so a reader across tenants sees its rows
  use Lagrange.Platform.DataCase, async: false
  @moduletag :committing
  @moduletag scenario: "routing/FR-041/S2"

  alias Lagrange.Hosting.Routing.Allocate

  @writers 8

  setup do
    name = "Busy Quay " <> Integer.to_string(System.unique_integer([:positive]))

    projects =
      for _ <- 1..@writers do
        %{id: Ash.UUID.generate(), name: name, tenant_id: Ash.UUID.generate()}
      end

    on_exit(fn ->
      :ok = Ecto.Adapters.SQL.Sandbox.checkout(Repo, sandbox: false)

      for project <- projects do
        Repo.query!("delete from routing_project_labels where project_id = $1", [
          Ecto.UUID.dump!(project.id)
        ])
      end
    end)

    {:ok, projects: projects}
  end

  test "concurrent allocations of one name yield distinct labels", ctx do
    results =
      ctx.projects
      |> Task.async_stream(&Allocate.allocate/1, max_concurrency: @writers, timeout: 30_000)
      |> Enum.map(fn {:ok, result} -> result end)

    assert Enum.all?(results, &match?({:ok, _}, &1)),
           "not every allocation completed: #{inspect(Enum.reject(results, &match?({:ok, _}, &1)))}"

    labels = Enum.map(results, fn {:ok, label} -> label end)

    assert length(Enum.uniq(labels)) == @writers,
           "#{@writers} projects share #{length(Enum.uniq(labels))} label(s): #{inspect(labels)}"

    stored =
      Enum.map(ctx.projects, fn project ->
        assert {:ok, %{label: label}} =
                 Lagrange.Hosting.Routing.project_label(project.id, authorize?: false)

        label
      end)

    assert Enum.sort(stored) == Enum.sort(labels)
  end
end
