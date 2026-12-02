defmodule Lagrange.Engine.Flow.Runner.Map do
  @moduledoc """
  The `map` step of `Lagrange.Engine.Flow.Runner` (`agents/FR-461`): its
  items dispatched as child jobs up to `max_concurrency`, each child run on
  its item, and the one join that settles the map with the results in item
  order.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Flow.Runner.Record
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts
  alias Lagrange.Engine.Steps

  @doc false
  def start_map(ctx, step) do
    items = items(ctx.state, step)
    started = Clock.now()

    case length(items) do
      0 ->
        Record.transact(fn ->
          Record.record!(ctx, step, %{
            step_kind: :map,
            input: %{"count" => 0},
            output: %{"results" => []},
            started_at: started
          })

          Runner.advance(Runner.put_state(ctx, step, []), Runner.successor(ctx, step))
        end)

      count ->
        [child | _] = step.steps
        dispatched = min(step.max_concurrency, count)

        Record.transact(fn ->
          Record.record!(ctx, step, %{
            step_kind: :map,
            input: %{"count" => count},
            checks: dispatched,
            outcome: nil,
            started_at: started,
            finished_at: nil
          })

          for item <- 0..(dispatched - 1), do: Record.enqueue!(ctx.run.id, child.name, item: item)
        end)
    end
  end

  @doc false
  def items(state, %Step{over: {source, key}}) do
    case get_in(state, [to_string(source), to_string(key)]) do
      items when is_list(items) -> items
      _none -> []
    end
  end

  @doc false
  def run_child(ctx, map, child) do
    items = items(ctx.state, map)
    ctx = %{ctx | state: Map.put(ctx.state, "item", Enum.at(items, ctx.item))}
    started = Clock.now()

    case Runner.body(ctx, child, started) do
      {:ok, output} ->
        Record.transact(fn ->
          Record.record!(ctx, child, %{output: output, started_at: started})
          join(ctx, map, child, length(items))
        end)

      {:submitted, _job_ref} ->
        Runner.failed(ctx, child, {:error, :job_in_map})

      failure ->
        Runner.failed(ctx, child, failure)
    end
  end

  @doc false
  def join(ctx, map, child, count) do
    run_id = ctx.run.id

    stage =
      Stage
      |> Ash.Query.filter(run_id == ^run_id and role == ^map.name and is_nil(item))
      |> Ash.Query.sort(attempt: :desc)
      |> Ash.Query.limit(1)
      |> Ash.Query.lock("FOR UPDATE")
      |> Ash.read_one!(authorize?: false)

    if is_nil(stage.finished_at), do: joined(ctx, map, child, count, stage), else: :ok
  end

  defp joined(ctx, map, child, count, stage) do
    stage =
      if stage.checks < count do
        Record.enqueue!(ctx.run.id, child.name, item: stage.checks, attempt: stage.attempt)
        Engine.settle_step!(stage, %{checks: stage.checks + 1}, scope: ctx.scope)
      else
        stage
      end

    children = children(ctx.run.id, child, stage)

    if length(children) == count do
      standings = standings(ctx, child, children)

      case Enum.find(children, &(standings[&1.id] not in [:approved, :skipped])) do
        %Stage{} = undecided ->
          Runner.ask!(ctx, child, undecided)

        nil ->
          results =
            children
            |> Enum.reject(&(standings[&1.id] == :skipped))
            |> StageProducts.load()
            |> Enum.map(&StageProducts.get(&1, :output))

          stage =
            Engine.settle_step!(
              stage,
              %{output: %{"results" => results}, outcome: :ok, finished_at: Clock.now()},
              scope: ctx.scope
            )

          Runner.settled!(%{ctx | item: nil}, map, stage)
      end
    end
  end

  defp children(run_id, child, map_stage) do
    since = map_stage.inserted_at

    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and role == ^child.name and not is_nil(item) and
        not is_nil(finished_at) and inserted_at >= ^since
    )
    |> Ash.Query.sort(item: :asc, attempt: :asc)
    |> Ash.read!(authorize?: false)
    |> Enum.reduce(%{}, &Map.put(&2, &1.item, &1))
    |> Map.values()
    |> Enum.sort_by(& &1.item)
  end

  defp standings(_ctx, %Step{ask: nil}, children), do: Map.new(children, &{&1.id, :approved})

  defp standings(ctx, _child, children) do
    gates = Runner.gates_on(Enum.map(children, & &1.id))
    Map.new(children, &{&1.id, Steps.standing(ctx.module, &1, gates)})
  end
end
