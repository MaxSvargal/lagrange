defmodule Lagrange.Engine.Port.AgentRuns.Refused do
  @moduledoc """
  A start, signal or gate answer the engine refused (`engine/FR-547`,
  `engine/FR-574`): `reason` is an atom a caller can match on, `detail`
  what the engine said, such as `{:gate_not_open, gate_id, state}`.
  """
  @moduledoc tier: :public
  use Splode.Error, fields: [:reason, :detail], class: :invalid

  @type t :: %__MODULE__{reason: atom(), detail: term()}

  @impl true
  def message(%{reason: :no_pipeline_registered}),
    do: "refused: no_pipeline_registered (#{Lagrange.Engine.Pipelines.none_registered()})"

  def message(%{reason: reason, detail: detail}) when detail in [nil, reason],
    do: "refused: #{reason}"

  def message(%{reason: reason, detail: detail}), do: "refused: #{reason} (#{inspect(detail)})"

  @doc false
  @spec from(term()) :: t()
  def from(%__MODULE__{} = refused), do: refused
  def from(reason) when is_atom(reason), do: exception(reason: reason, detail: reason)
  def from({:run_finished, state}), do: exception(reason: :run_finished, detail: state)

  def from(detail) when is_tuple(detail) and is_atom(elem(detail, 0)),
    do: exception(reason: elem(detail, 0), detail: detail)

  def from(%{errors: errors} = error) when is_list(errors) do
    Enum.find(
      errors,
      exception(reason: Map.get(error, :class, :unknown), detail: error),
      &is_struct(&1, __MODULE__)
    )
  end

  def from(detail), do: exception(reason: :unknown, detail: detail)
end
