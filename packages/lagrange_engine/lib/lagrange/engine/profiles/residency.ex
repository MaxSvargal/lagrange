defmodule Lagrange.Engine.Profiles.Residency do
  @moduledoc """
  Keeps a call's classified data inside the deployment's residency
  (`model-access/FR-064`). Pure: the `%Context{}` carries the classes the
  call `sends`, the deployment's `residency` and each tier's `candidates`.

  A class the residency does not name goes anywhere. For the classes it
  names, the allowed jurisdictions are those every one of them allows, and
  the tier's first candidate binding in one of them wins.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Profiles.Context

  @type refusal :: %{classes: [atom()], allowed: [atom()]}

  @doc """
  `:unrestricted` when the call sends no class the residency names,
  `{:ok, candidate}` for the binding it runs on, or `{:error, refusal}`
  when no candidate is left.
  """
  @spec bind(Context.t(), atom() | nil) :: :unrestricted | {:ok, map()} | {:error, refusal()}
  def bind(%Context{residency: residency}, _tier) when residency in [nil, %{}],
    do: :unrestricted

  def bind(%Context{residency: residency, sends: sends} = context, tier) do
    case Enum.filter(sends, &Map.has_key?(residency, &1)) do
      [] -> :unrestricted
      classes -> pick(context, tier, classes, allowed(residency, classes))
    end
  end

  defp allowed(residency, classes) do
    classes
    |> Enum.map(&MapSet.new(Map.fetch!(residency, &1)))
    |> Enum.reduce(&MapSet.intersection/2)
    |> Enum.sort()
  end

  defp pick(context, tier, classes, allowed) do
    candidates = Map.get(context.candidates || %{}, tier, [])

    case Enum.find(candidates, &(&1.jurisdiction in allowed)) do
      nil -> {:error, %{classes: classes, allowed: allowed}}
      candidate -> {:ok, candidate}
    end
  end
end
