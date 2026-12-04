if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.Report do
    @moduledoc """
    What a driven run reached (`engine/FR-447`): the run, its stages in order,
    its check verdicts, its open gate if any, its declared artifacts, its
    events, each flow step's state and answers (`engine/FR-481`), and why the kit stopped driving it: the run `:ended`, parked at a
    `:gate`, waits on a `:signal` or a `:timer`, or reached the bound role of
    `{:until, role}` (nil when it was not driven).
    """
    @moduledoc tier: :public

    alias Lagrange.Engine
    alias Lagrange.Engine.Check.Verdict

    defstruct [
      :run,
      :scope,
      :gate,
      :stop,
      stages: [],
      verdicts: [],
      gates: [],
      artifacts: [],
      events: [],
      steps: [],
      listeners: []
    ]

    @type t :: %__MODULE__{
            run: Engine.Run.t(),
            scope: term(),
            stages: [Engine.Stage.t()],
            verdicts: [Verdict.t()],
            gate: Engine.Gate.t() | nil,
            gates: [Engine.Gate.t()],
            artifacts: [Engine.Artifact.t()],
            events: [Engine.RunEvent.t()],
            steps: [Lagrange.Engine.Steps.entry()],
            listeners: [String.t()],
            stop: stop() | nil
          }

    @type stop :: :ended | :gate | :signal | :timer | {:until, atom()}

    @doc "Reads the report of run `run_id` as `scope` sees it."
    @spec read(String.t(), term()) :: t()
    def read(run_id, scope) do
      events = Engine.list_events_for_run!(run_id, scope: scope)
      gates = Engine.list_gates_for_run!(run_id, scope: scope)
      engine_types = Lagrange.Engine.Artifacts.engine_types()

      report = %__MODULE__{
        run: Engine.get_run!(run_id, scope: scope),
        scope: scope,
        stages:
          run_id
          |> Engine.list_stages_for_run!(scope: scope)
          |> Lagrange.Engine.StageProducts.load()
          |> Enum.map(&Lagrange.Engine.StageProducts.view/1),
        verdicts: for(%{kind: :check_judged, payload: payload} <- events, do: verdict(payload)),
        gate: Enum.find(gates, &(&1.state == :open)),
        gates: gates,
        artifacts:
          run_id
          |> Engine.list_run_artifacts!(scope: scope)
          |> Enum.reject(&(&1.type in engine_types)),
        events: events
      }

      report = %{report | steps: Lagrange.Engine.Steps.state(report)}
      :ok = Lagrange.Engine.Test.CoverageFormatter.collect(report)
      report
    end

    defp verdict(payload) do
      %Verdict{
        check: atom(field(payload, :check)),
        verdict: atom(field(payload, :verdict)),
        blocking: field(payload, :blocking),
        artifact_id: field(payload, :artifact_id),
        duration_ms: field(payload, :duration_ms),
        report: field(payload, :report),
        reason: field(payload, :reason)
      }
    end

    defp field(payload, key), do: Map.get(payload, key, Map.get(payload, Atom.to_string(key)))

    defp atom(value) when is_binary(value), do: String.to_existing_atom(value)
    defp atom(value), do: value
  end
end
