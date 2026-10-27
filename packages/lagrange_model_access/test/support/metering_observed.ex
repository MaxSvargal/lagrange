defmodule Lagrange.ModelAccess.TestSupport.MeteringObserved do
  @moduledoc "The consumption records and accounting gaps `Lagrange.ModelAccess.Consumption.record_delegated/3` left for one run."

  require Ash.Query

  @doc "The run's consumption records once the platform's jobs settle, string-keyed, atoms and decimals as strings."
  @spec units(String.t()) :: [map()]
  def units(run_ref) do
    :ok = Lagrange.Platform.Test.settle()

    Lagrange.Metering.ConsumptionRecord
    |> Ash.Query.filter(run_ref == ^run_ref)
    |> Ash.read!(authorize?: false)
    |> Enum.map(fn record ->
      for {key, value} <- Map.from_struct(record),
          not String.starts_with?("#{key}", "__"),
          into: %{},
          do: {to_string(key), text(value)}
    end)
  end

  @doc "The accounting gaps written for `run_ref`."
  @spec gaps(String.t()) :: [struct()]
  def gaps(run_ref) do
    Lagrange.Metering.AccountingGap
    |> Ash.Query.filter(run_ref == ^run_ref)
    |> Ash.read!(authorize?: false)
  end

  defp text(value) when is_atom(value) and not is_nil(value) and not is_boolean(value),
    do: Atom.to_string(value)

  defp text(%Decimal{} = value), do: Decimal.to_string(value)
  defp text(value), do: value
end
