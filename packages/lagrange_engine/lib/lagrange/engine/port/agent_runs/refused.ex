defmodule Lagrange.Engine.Port.AgentRuns.Refused do
  @moduledoc """
  A start, signal or gate answer the engine refused (`engine/FR-547`,
  `engine/FR-574`): `reason` is an atom a caller can match on, `detail`
  what the engine said, such as `{:gate_not_open, gate_id, state}`;
  `text`, when set, the message a product's user reads.
  """
  @moduledoc tier: :public
  use Splode.Error, fields: [:reason, :detail, :text], class: :invalid

  @type t :: %__MODULE__{reason: atom(), detail: term(), text: String.t() | nil}

  @impl true
  def message(%{text: text}) when is_binary(text), do: text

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
    Enum.find_value(errors, exception(reason: Map.get(error, :class, :unknown), detail: error), fn
      %__MODULE__{} = refused -> %{refused | text: nil}
      _other -> nil
    end)
  end

  def from(detail), do: exception(reason: :unknown, detail: detail)

  @doc false
  @spec run_not_started(term()) :: t()
  def run_not_started(reason), do: %{from(reason) | text: not_started(reason)}

  defp not_started(:no_pipeline_registered),
    do: "the run could not start: #{Lagrange.Engine.Pipelines.none_registered()}"

  defp not_started(reason), do: "the run could not start: #{inspect(reason)}"
end
