defmodule Lagrange.Engine.ForRunOrderTest do
  @moduledoc "A run's stages and gates read in id order when their `inserted_at` ties."
  use Lagrange.Engine.Test.Case, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Stage

  setup ctx do
    thread =
      Engine.open_thread!(ctx.tenant.id, ctx.project.id, %{title: "order"}, scope: ctx.scope)

    run =
      %{
        tenant_id: ctx.tenant.id,
        thread_id: thread.id,
        project_id: ctx.project.id,
        route: :echo,
        instruction: "order",
        scope_snapshot: %{"tenant_id" => ctx.tenant.id}
      }
      |> Engine.admit_run!(scope: ctx.scope)
      |> Engine.start_run!(%{current_stage: :shout}, scope: ctx.scope)

    stages =
      for role <- [:shout, :say],
          do:
            Engine.begin_stage!(%{run_id: run.id, role: role, attempt: 1, input: %{}},
              scope: ctx.scope
            )

    {:ok, gate} = Gates.open(hd(stages), :echo_ack, scope: ctx.scope)

    gate =
      gate
      |> Ash.Changeset.for_update(:decide, %{decision: %{"action" => "approve"}})
      |> Ash.update!(authorize?: false)

    %{run: run, stages: stages, gates: [gate, %{id: copy("engine_gates", gate)}]}
  end

  defp copy(table, row) do
    id = Ash.UUIDv7.generate()

    Lagrange.Platform.TestRepo.query!(
      "INSERT INTO #{table} SELECT (jsonb_populate_record(NULL::#{table}, to_jsonb(t) || jsonb_build_object('id', $2::uuid))).* FROM #{table} t WHERE id = $1",
      [Ecto.UUID.dump!(row.id), Ecto.UUID.dump!(id)]
    )

    id
  end

  @tag subject: "Lagrange.Engine.Stage/for-run-reads-id-order-ties"
  test "two stages and two gates inserted at one instant read in id order, 20 times", ctx do
    for {table, [first | _] = rows} <- [engine_stages: ctx.stages, engine_gates: ctx.gates] do
      tie(to_string(table), rows)
      touch(to_string(table), first)
    end

    for _ <- 1..20 do
      assert ids(Stage, ctx.run) == ids(ctx.stages)
      assert ids(Gate, ctx.run) == ids(ctx.gates)
    end
  end

  defp tie(table, rows) do
    Lagrange.Platform.TestRepo.query!(
      "UPDATE #{table} SET inserted_at = '2026-01-01 00:00:00' WHERE id = ANY($1)",
      [Enum.map(rows, &Ecto.UUID.dump!(&1.id))]
    )
  end

  defp touch(table, row) do
    Lagrange.Platform.TestRepo.query!(
      "UPDATE #{table} SET inserted_at = inserted_at WHERE id = $1",
      [
        Ecto.UUID.dump!(row.id)
      ]
    )
  end

  defp ids(resource, run) do
    resource
    |> Ash.Query.for_read(:for_run, %{run_id: run.id})
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.id)
  end

  defp ids(rows), do: rows |> Enum.map(& &1.id) |> Enum.sort()
end
