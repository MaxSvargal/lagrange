if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.Race do
    @moduledoc """
    A trigger raced against a decision on one parked gate (`testing/FR-038/S2`).

        race(:expire, :decide, one_winner: true, run: {MyPipeline, "prompt"})

    defines a test that parks a run of the pipeline at its gate, runs the
    expiry and the decision concurrently, and asserts that one changed the run
    and the other was refused.
    """
    @moduledoc tier: :internal

    alias Lagrange.Engine
    alias Lagrange.Engine.Gates
    alias Lagrange.Engine.Test.Report

    @sides [:expire, :decide]

    @type outcome :: %{changed: [atom()], refused: [atom()], other: [{atom(), term()}]}

    defmacro race(first, second, opts) do
      {pipeline, prompt} = Keyword.fetch!(opts, :run)
      name = "race #{inspect(first)} against #{inspect(second)} has one winner"

      quote do
        test unquote(name), context do
          parked =
            Lagrange.Engine.Test.run(unquote(pipeline), unquote(prompt),
              scope: Map.fetch!(context, :scope)
            )

          outcome =
            Lagrange.Engine.Test.Race.check(
              parked,
              unquote(first),
              unquote(second),
              unquote(opts)
            )

          if Keyword.get(unquote(opts), :one_winner, true) do
            assert length(outcome.changed) == 1 and length(outcome.refused) == 1 and
                     outcome.other == [],
                   "expected one of #{inspect(unquote(first))} and #{inspect(unquote(second))} " <>
                     "to change the run, got #{inspect(outcome)}"
          end
        end
      end
    end

    @doc """
    Runs `first` and `second` concurrently on the open gate of `parked`, each
    from the gate as read while open, and sorts them by whether they changed
    the run. `decision:` is the action the decision answers by, the first
    declared one by default.
    """
    @spec check(Report.t(), atom(), atom(), keyword()) :: outcome()
    def check(%Report{gate: %{state: :open} = gate} = parked, first, second, opts)
        when first in @sides and second in @sides do
      answers =
        [first, second]
        |> Task.async_stream(&{&1, side(&1, gate, parked, opts)},
          max_concurrency: 2,
          timeout: 60_000
        )
        |> Enum.map(fn {:ok, answer} -> answer end)

      %{
        changed: for({side, {:ok, _}} <- answers, do: side),
        refused: for({side, {:error, reason}} <- answers, refused?(reason), do: side),
        other: for({side, {:error, reason}} <- answers, not refused?(reason), do: {side, reason})
      }
    end

    defp side(:expire, gate, _parked, _opts), do: Engine.expire_gate(gate, %{}, authorize?: false)

    defp side(:decide, gate, %Report{scope: scope}, opts),
      do: Gates.decide(gate.id, Keyword.get(opts, :decision), %{}, scope: scope)

    defp refused?({:gate_not_open, _id, _state}), do: true
    defp refused?(reason), do: Lagrange.Engine.Transitions.refused?(reason)
  end
end
