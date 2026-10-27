defmodule Lagrange.Engine.Flow.Checks do
  @moduledoc """
  A step's `requires`, `ensures` and `invariant`, each through
  `Lagrange.Verification.Runtime.check/5` under the step's subject key
  (`verification/FR-005`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Verification.Runtime

  @doc "The subject key of `step` of `flow`."
  @spec subject(module(), Step.t()) :: String.t()
  def subject(flow, %Step{name: name}), do: "#{inspect(flow)}.#{name}"

  @doc false
  @spec requires(module(), Step.t(), map(), term(), map()) :: :ok
  def requires(flow, step, state, context, meta),
    do: check(flow, step, :requires, [state, context], meta)

  @doc false
  @spec ensures(module(), Step.t(), map(), map(), map()) :: :ok
  def ensures(flow, step, output, state, meta),
    do: check(flow, step, :ensures, [output, state], meta)

  @doc false
  @spec invariant(module(), Step.t(), map(), term(), map()) :: :ok
  def invariant(flow, step, state_after, context, meta),
    do: check(flow, step, :invariant, [state_after, context], meta)

  @doc false
  @spec accepts?(Step.t(), map(), term()) :: boolean()
  def accepts?(%Step{requires: nil}, _state, _context), do: true

  def accepts?(%Step{requires: check}, state, context),
    do: Runtime.holds?(check, [state, context])

  defp check(flow, step, check, args, meta) do
    case Map.get(step, check) do
      nil ->
        :ok

      reference ->
        Runtime.check(
          subject(flow, step),
          check,
          Runtime.name(reference, 2),
          Runtime.holds?(reference, args),
          Map.put(meta, :detail, %{"step" => to_string(step.name)})
        )
    end
  end
end
