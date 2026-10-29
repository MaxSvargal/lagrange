defmodule Lagrange.Hosting.Publish.Estimate do
  @moduledoc """
  How long each publish phase usually takes, as the median over the
  platform's recent live deployments (`sandbox/FR-257`).

  Only durations leave this module, never a row: the read crosses owners.
  """
  require Ash.Query

  alias Lagrange.Hosting.Deployment

  @phases [:proving, :building, :migrating, :applying, :smoking]
  @fixed %{
    proving: 30_000,
    building: 240_000,
    migrating: 10_000,
    applying: 30_000,
    smoking: 20_000
  }
  @sample 50
  @minimum 5

  @typedoc "Phase to its usual duration in milliseconds."
  @type t :: %{required(atom()) => pos_integer()}

  @doc "The working phases in the order a deployment walks them."
  @spec phases() :: [atom()]
  def phases, do: @phases

  @doc "The shares used while too few deployments went live to take a median."
  @spec fixed() :: t()
  def fixed, do: @fixed

  @doc "Each phase's median duration, or its fixed share where fewer than five samples exist."
  @spec medians() :: t()
  def medians do
    Deployment
    |> Ash.Query.filter(state == :live)
    |> Ash.Query.sort(id: :desc)
    |> Ash.Query.limit(@sample)
    |> Ash.Query.select([:phase_times])
    |> Ash.read(authorize?: false)
    |> case do
      {:ok, deployments} -> deployments |> Enum.map(& &1.phase_times) |> medians()
      {:error, _unreadable} -> @fixed
    end
  end

  @doc "`medians/0` over the given phase-time maps."
  @spec medians([map()]) :: t()
  def medians(phase_times) do
    samples = Enum.flat_map(phase_times, &durations/1)

    Map.new(@phases, fn phase ->
      case for({^phase, ms} <- samples, do: ms) do
        list when length(list) >= @minimum -> {phase, max(median(list), 1)}
        _too_few -> {phase, Map.fetch!(@fixed, phase)}
      end
    end)
  end

  defp durations(times) do
    states = @phases ++ [:live]

    for {state, next} <- Enum.zip(states, Enum.drop(states, 1)),
        from = parse(times[to_string(state)]),
        to = parse(times[to_string(next)]),
        do: {state, DateTime.diff(to, from, :millisecond)}
  end

  defp parse(iso) when is_binary(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, at, _offset} -> at
      _invalid -> nil
    end
  end

  defp parse(_absent), do: nil

  defp median(list) do
    sorted = Enum.sort(list)
    Enum.at(sorted, div(length(sorted), 2))
  end
end
