defmodule Gatehouse.OpenSpec.Metrics do
  @moduledoc """
  The weekly figures of `verification/FR-1130` to `FR-1134`. `week/2` is a
  pure function of the events (as decoded, test and excluded rows
  included), the first-parent history of the base that
  `Gatehouse.OpenSpec.Metrics.History` reads, and the change metadata,
  over a window; `mix gatehouse.metrics` reads those and prints the report.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.Metrics.{
    Cost,
    Defects,
    Delivery,
    Landed,
    Operations,
    Outcomes,
    Predictions
  }

  @type window :: %{from: DateTime.t(), to: DateTime.t()}
  @type commit :: %{
          sha: String.t(),
          at: DateTime.t(),
          parents: [String.t()],
          subject: String.t(),
          lane: String.t() | nil,
          first_at: DateTime.t() | nil,
          reverts: String.t() | nil,
          ticks: [{String.t(), String.t()}],
          rewrites: [{String.t(), String.t()}],
          scr: [{String.t(), String.t()}],
          approved: [String.t()],
          accepted: boolean()
        }
  @type inputs :: %{
          optional(:events) => [map()],
          optional(:history) => [commit()],
          optional(:changes) => %{String.t() => map()},
          optional(:test_runs) => non_neg_integer() | nil,
          optional(:now) => DateTime.t()
        }

  @doc """
  The report of `window`: the landings on the base, the escaped defects,
  the cost, per lane and per change the lead time, first-pass attempts
  and rework, the waits, agent reliability and review quality, and the
  delivery figures of `Gatehouse.OpenSpec.Metrics.Delivery`, and the
  predictions scored per author (`Gatehouse.OpenSpec.Metrics.Predictions`).
  """
  @spec week(inputs(), window()) :: map()
  def week(inputs, window) do
    events = usable(Map.get(inputs, :events, []))
    history = Map.get(inputs, :history, [])

    ctx = %{
      events: events,
      history: history,
      landed: Landed.landings(events, history),
      changes: Map.get(inputs, :changes, %{}),
      window: window,
      now: Map.get(inputs, :now, window.to)
    }

    defects = Defects.figures(ctx)

    cost = Cost.figures(ctx)

    %{window: window, landings: length(landings(ctx)), defects: defects, cost: cost}
    |> Map.merge(Outcomes.figures(ctx))
    |> Map.merge(Operations.figures(ctx, defects))
    |> Map.merge(Delivery.figures(ctx, cost))
    |> Map.merge(Predictions.figures(ctx))
  end

  @doc false
  # The events a figure reads: no exclusion rows, test rows or excluded events.
  @spec usable([map()]) :: [map()]
  def usable(events) do
    excluded = Gatehouse.Events.excluded(events)

    for %{"kind" => kind} = event <- events,
        kind != "exclude",
        event["test"] != true,
        not MapSet.member?(excluded, event["id"]),
        do: event
  end

  @doc false
  # The landings on the base in the window: those the `task_landed` events
  # name when there are any, else merges and direct commits that tick a
  # task; reverts are not landings.
  @spec landings(map()) :: [commit()]
  def landings(ctx) do
    commits = Map.get(ctx, :landed) || ctx.history
    Enum.filter(commits, &(landing?(&1) and within?(&1.at, ctx.window)))
  end

  @doc false
  @spec landing?(commit()) :: boolean()
  def landing?(commit),
    do: commit.reverts == nil and (length(commit.parents) > 1 or commit.ticks != [])

  @doc false
  @spec within?(DateTime.t() | nil, window()) :: boolean()
  def within?(nil, _window), do: false

  def within?(at, window),
    do: DateTime.compare(at, window.from) != :lt and DateTime.compare(at, window.to) == :lt

  @doc false
  @spec at(map()) :: DateTime.t() | nil
  def at(%{"at" => text}) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  def at(_event), do: nil

  @doc false
  @spec in_window([map()], window(), String.t() | [String.t()]) :: [map()]
  def in_window(events, window, kinds),
    do: for(e <- events, e["kind"] in List.wrap(kinds), within?(at(e), window), do: e)

  @doc false
  @spec same_sha?(String.t() | nil, String.t() | nil) :: boolean()
  def same_sha?(a, b) when is_binary(a) and is_binary(b) and a != "" and b != "",
    do: String.starts_with?(a, b) or String.starts_with?(b, a)

  def same_sha?(_a, _b), do: false

  @doc false
  @spec passed?(map()) :: boolean()
  def passed?(event), do: event["data"]["status"] in ~w(passed ok)

  @doc false
  @spec failed?(map()) :: boolean()
  def failed?(event), do: event["data"]["status"] in ~w(failed blocked)

  @doc false
  # The `{id, step}` pairs a `step_flake` clears: each clears the latest
  # earlier failed event of `kind` on its lane and gate that failed its step.
  @spec flake_marks([map()], String.t(), (map() -> [String.t()])) :: MapSet.t()
  def flake_marks(events, kind, steps_of) do
    indexed = Enum.with_index(events)
    failed = for {%{"kind" => ^kind} = e, i} <- indexed, steps_of.(e) != [], do: {e, i}

    for {%{"kind" => "step_flake", "data" => %{"step" => step} = data} = flake, at} <- indexed,
        {run, _} <- [Enum.filter(failed, &clears?(&1, flake, data, at, steps_of)) |> List.last()],
        into: MapSet.new(),
        do: {run["id"], step}
  end

  defp clears?({run, i}, flake, data, at, steps_of),
    do:
      i < at and run["lane"] == flake["lane"] and run["data"]["gate"] == data["gate"] and
        data["step"] in steps_of.(run)

  @doc false
  # The `p` quantile (0..1) of `values`, interpolated between ranks; nil for none.
  @spec quantile([number()], float()) :: float() | nil
  def quantile([], _p), do: nil

  def quantile(values, p) do
    sorted = Enum.sort(values)
    h = (length(sorted) - 1) * p
    low = Enum.at(sorted, floor(h))
    high = Enum.at(sorted, ceil(h))
    (low + (h - floor(h)) * (high - low)) / 1
  end

  @doc false
  @spec minutes(DateTime.t(), DateTime.t()) :: integer()
  def minutes(from, to), do: div(DateTime.diff(to, from), 60)
end
