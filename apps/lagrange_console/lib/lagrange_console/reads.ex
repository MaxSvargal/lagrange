defmodule LagrangeConsole.Reads do
  @moduledoc """
  The console's reads of the platform (design D1): sources, subject states
  and their changes, and metric series, all through the observability
  domain, with no actor: the host's basic auth is the gate (`monitoring-console/FR-032`).
  """
  require Ash.Query

  alias Lagrange.Observability
  alias LagrangeConsole.Projects
  alias Lagrange.Observability.{State, StateEvent}

  @seen_seconds 6 * 3600

  @type point :: %{
          required(:at) => DateTime.t(),
          required(:value) => number(),
          required(:tags) => map(),
          optional(:max) => number() | nil
        }

  @spec sources() :: [Observability.Source.t()]
  def sources do
    [authorize?: false]
    |> Observability.list_sources!()
    |> Enum.filter(&is_nil(&1.revoked_at))
    |> Enum.sort_by(& &1.name)
  end

  @doc "Each source's host name and repositories, from its records of the last #{div(@seen_seconds, 3600)} hours."
  @spec seen() :: map()
  def seen, do: Observability.record_sources(DateTime.add(DateTime.utc_now(), -@seen_seconds))

  @doc "The current subjects of `kinds`."
  @spec states([String.t()]) :: [State.t()]
  def states(kinds) do
    State
    |> Ash.Query.filter(subject_kind in ^kinds)
    |> then(&Observability.list_states!(query: &1, authorize?: false))
  end

  @doc "The changes of subjects of `kinds` since `from`, oldest first."
  @spec changes([String.t()], DateTime.t()) :: [StateEvent.t()]
  def changes(kinds, from) do
    Observability.state_changes!(kinds, from, authorize?: false)
  end

  @doc "The event records of envelope kinds `kinds` in the last `seconds`, oldest first, kept to `scope`'s repository when set; `opts` go to `Observability.events/3`."
  @spec events([String.t()], pos_integer(), String.t() | nil, keyword()) :: [map()]
  def events(kinds, seconds, scope \\ nil, opts \\ []) do
    now = DateTime.utc_now()

    Observability.events(
      kinds,
      {DateTime.add(now, -seconds), DateTime.add(now, 1)},
      Keyword.put(opts, :repo, Projects.query(scope))
    )
  end

  @doc "The `gate_step` records of the last `seconds` per source and step, and the failed ones, kept to `scope`'s repository when set."
  @spec gate_steps(pos_integer(), String.t() | nil) :: %{steps: [map()], failed: [map()]}
  def gate_steps(seconds, scope) do
    now = DateTime.utc_now()

    Observability.gate_steps(
      {DateTime.add(now, -seconds), DateTime.add(now, 1)},
      Projects.query(scope)
    )
  end

  @doc "Each metric name's and event kind's record count and last time in the last `seconds`."
  @spec counts(pos_integer()) :: map()
  def counts(seconds) do
    now = DateTime.utc_now()
    Observability.record_counts({DateTime.add(now, -seconds), DateTime.add(now, 1)})
  end

  @doc """
  `metric` of `source` over `range` (seconds before now, or `{from, to}`) with
  its resolution; a rolled point's value is its mean.
  """
  @spec series(String.t(), Observability.Source.t(), pos_integer() | {DateTime.t(), DateTime.t()}) ::
          %{resolution: atom(), points: [point()]}
  def series(metric, source, range) do
    %{resolution: resolution, points: points} = Observability.series(metric, source, range)
    %{resolution: resolution, points: Enum.map(points, &point/1)}
  end

  @doc "A chart reader of `metric` of `source`, keeping the points whose tags hold `tags`."
  @spec reader(String.t(), Observability.Source.t(), map()) :: (DateTime.t(), DateTime.t() ->
                                                                  map())
  def reader(metric, source, tags \\ %{}) do
    fn from, to ->
      read = series(metric, source, {from, to})
      %{read | points: Enum.filter(read.points, &tagged?(&1, tags))}
    end
  end

  @doc "Whether `point`'s tags hold every pair of `tags`."
  @spec tagged?(point(), map()) :: boolean()
  def tagged?(point, tags), do: Enum.all?(tags, fn {k, v} -> point.tags[k] == v end)

  defp point(%{count: count, value: value} = point) when is_number(value) and count > 0,
    do: %{at: point.time, value: value / count, tags: point.tags || %{}, max: point[:max]}

  defp point(point), do: %{at: point.time, value: number(point.value), tags: point.tags || %{}}

  defp number(value) when is_number(value), do: value
  defp number(value) when is_binary(value), do: String.to_integer(value)
  defp number(_value), do: 0
end
