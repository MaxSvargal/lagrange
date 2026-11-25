defmodule Lagrange.Engine.Flow.Observability do
  @moduledoc """
  A flow's `observability` section (`observability/FR-005`): `slo` on the
  whole run or on one step. The verifier refuses an `slo` on an undeclared
  step and a success ratio outside (0, 1).
  """
  @moduledoc tier: :internal

  defmodule Slo do
    @moduledoc "One declared objective (`observability/FR-005`)."
    @moduledoc tier: :internal
    defstruct [:target, :p50, :p90, :p95, :p99, :success, :__spark_metadata__]

    @type t :: %__MODULE__{}
  end

  @slo_schema [
    target: [type: :atom, doc: "The step; the whole run when omitted."],
    p50: [type: :pos_integer, doc: "Milliseconds."],
    p90: [type: :pos_integer, doc: "Milliseconds."],
    p95: [type: :pos_integer, doc: "Milliseconds."],
    p99: [type: :pos_integer, doc: "Milliseconds."],
    success: [type: :float, doc: "The share of runs that end well, in (0, 1)."]
  ]

  @slo %Spark.Dsl.Entity{
    name: :slo,
    describe: "An objective on the run, or on the step it names.",
    examples: ["slo :publish, p95: 800, success: 0.99"],
    target: Slo,
    args: [{:optional, :target}],
    schema: @slo_schema
  }

  @section %Spark.Dsl.Section{
    name: :observability,
    describe: "The flow's objectives.",
    examples: [
      """
      observability do
        slo p95: 60_000
        slo :publish, p95: 800, success: 0.99
      end
      """
    ],
    entities: [@slo]
  }

  @doc "The declared objectives."
  @spec slos(module() | map()) :: [Slo.t()]
  def slos(dsl), do: Spark.Dsl.Extension.get_entities(dsl, [:observability])

  use Spark.Dsl.Extension,
    sections: [@section],
    verifiers: [Lagrange.Engine.Flow.Observability.Verifier]
end

defmodule Lagrange.Engine.Flow.Observability.Verifier do
  @moduledoc "Refuses an `slo` on an undeclared step or with a ratio outside (0, 1) (`observability/FR-005`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    module = Verifier.get_persisted(dsl, :module)
    steps = Verifier.get_persisted(dsl, :flow_steps, [])
    names = MapSet.new(Enum.flat_map(steps, &[&1 | &1.steps]), & &1.name)

    stages =
      dsl |> Verifier.get_persisted(:stages, []) |> MapSet.new(&Map.get(&1, :role))

    errors =
      for slo <- Verifier.get_entities(dsl, [:observability]),
          message = problem(slo, MapSet.union(names, stages)),
          do: message

    case errors do
      [] ->
        :ok

      [message | _] ->
        {:error,
         Spark.Error.DslError.exception(
           module: module,
           path: [:observability, :slo],
           message: message
         )}
    end
  end

  defp problem(slo, names) do
    cond do
      is_atom(slo.target) and slo.target != nil and not MapSet.member?(names, slo.target) ->
        "slo names #{inspect(slo.target)}, which is not a step of this flow"

      is_float(slo.success) and (slo.success <= 0 or slo.success >= 1) ->
        "slo success #{slo.success} is outside (0, 1)"

      Enum.all?([slo.p50, slo.p90, slo.p95, slo.p99, slo.success], &is_nil/1) ->
        "slo declares no objective: give p50, p90, p95, p99 or success"

      true ->
        nil
    end
  end
end
