defmodule Lagrange.Loop.Predictions do
  @moduledoc """
  The due scoring of predicted effects (`coding-loop/FR-2048`, design D10).
  A direction or a strategy bet with `op` and `value` is read once, at the
  first window at or after `after` days (default 7) past its writing,
  through the `EffectCheck` reader; one `prediction_scored` gatehouse event
  records its author (the operator or `tool:NAME`), the outcome (`held`,
  `missed`, or `unmeasured` when the source gives no figure) and whether
  the operator reverted it.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.{EffectCheck, Orchestrator}
  alias Lagrange.Loop.Store.{Event, Item}

  @ops %{"<=" => &<=/2, "<" => &</2, ">=" => &>=/2, ">" => &>/2, "==" => &==/2}
  @after_days 7

  @doc """
  Scores the predictions of `root` due at `now`. `read:` replaces the
  reader, `fn source, prediction -> {:ok, number} | {:error, reason} end`.
  The data of the events written.
  """
  @spec score(Path.t(), DateTime.t(), keyword()) :: [map()]
  def score(root, now, opts \\ []) do
    read = opts[:read] || (&EffectCheck.read(&1, &2, Store.outcomes(Store.dir(root), 500), []))

    scored =
      MapSet.new(
        Gatehouse.Events.read(root, kind: "prediction_scored", with_test: true),
        & &1["data"]["key"]
      )

    reverted = MapSet.new(reverts(root))

    for {key, at, p} <- predictions(root),
        p["op"],
        not MapSet.member?(scored, key),
        DateTime.diff(now, at) >= (p["after"] || @after_days) * 86_400 do
      data = %{
        "key" => key,
        "author" => if(p["tool"], do: "tool:#{p["tool"]}", else: p["operator"] || "operator"),
        "outcome" => outcome(read.(p["source"], p), p),
        "reverted" => MapSet.member?(reverted, key)
      }

      Gatehouse.Events.append(root, "prediction_scored", data)
      data
    end
  end

  defp predictions(root) do
    directions =
      for item <-
            Item
            |> Ash.Query.filter(repo_root == ^root and kind == "direction")
            |> Ash.read!(),
          do: {item.key, item.inserted_at, item.data}

    bets =
      for entry <- Orchestrator.list(root, kind: "strategy"),
          {bet, i} <- Enum.with_index(List.wrap(entry.data["bets"]), 1),
          is_map(bet),
          do:
            {"bet:#{entry.key}:#{i}", entry.inserted_at,
             Map.merge(bet, Map.take(entry.data, ~w(operator tool)))}

    directions ++ bets
  end

  defp reverts(root) do
    for e <-
          Event
          |> Ash.Query.filter(repo_root == ^root and kind == "direction_reverted")
          |> Ash.read!(),
        do: e.data["key"]
  end

  defp outcome({:ok, read}, p) when is_number(read) do
    with test when is_function(test) <- @ops[p["op"]],
         {limit, ""} <- Float.parse(to_string(p["value"])) do
      if test.(read, limit), do: "held", else: "missed"
    else
      _ -> "unmeasured"
    end
  end

  defp outcome(_reading, _p), do: "unmeasured"
end
