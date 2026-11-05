defmodule Lagrange.Engine.Port.AgentRuns.Refused do
  @moduledoc """
  A start or signal `Lagrange.Engine.Port.AgentRuns` refused (`engine/FR-547`):
  `reason` is an atom a caller can match on, `detail` what the engine said.
  """
  @moduledoc tier: :public
  use Splode.Error, fields: [:reason, :detail], class: :invalid

  @type t :: %__MODULE__{reason: atom(), detail: term()}

  @impl true
  def message(%{reason: reason, detail: nil}), do: "refused: #{reason}"
  def message(%{reason: reason, detail: detail}), do: "refused: #{reason} (#{inspect(detail)})"

  @doc false
  @spec from(term()) :: t()
  def from(%__MODULE__{} = refused), do: refused
  def from(%Lagrange.Engine.Run.Request.Refused{reason: reason}), do: from(reason)
  def from(reason) when is_atom(reason), do: exception(reason: reason)
  def from({:run_finished, state}), do: exception(reason: :run_finished, detail: state)

  def from(detail) when is_tuple(detail) and is_atom(elem(detail, 0)),
    do: exception(reason: elem(detail, 0), detail: detail)

  def from(%{errors: errors} = error) when is_list(errors) do
    Enum.find_value(errors, exception(reason: Map.get(error, :class, :unknown), detail: error), fn
      %Lagrange.Engine.Run.Request.Refused{} = refused -> from(refused)
      _other -> nil
    end)
  end

  def from(detail), do: exception(reason: :unknown, detail: detail)
end
