defmodule Lagrange.Loop.Stand.Tuning do
  @moduledoc """
  A loop setting tried under a guard (`coding-loop/FR-2192`). `open/4`
  sets the `Lagrange.Loop.Store.Setting` row the next turn reads and
  records a `tuning` event with the old value, the guard, `N` and the
  baseline. `check/0`, run by the health pass, scores each finished run
  that read the new value: a breach restores the old value and records
  `tuning_reverted`, `N` runs within the guard record `tuning_kept`. A key
  has at most one open tuning; `findings/0` raises `tuning:<key>` while a
  key's last tuning was reverted.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Stand.Score
  alias Lagrange.Loop.Store.{Event, Loop, Setting}

  @keys ~w(coder_effort coder_model planner_effort planner_model)
  @kinds ~w(tuning tuning_kept tuning_reverted)

  @doc "The keys a tuning may set; the runner reads them at a session's start."
  def keys, do: @keys

  @doc "The tuned model entry of `role`: `entry` with each set `<role>_effort` and `<role>_model`."
  def apply(entry, role) do
    values = Map.new(Ash.read!(Setting), &{&1.key, &1.value})

    Enum.reduce([effort: "#{role}_effort", model: "#{role}_model"], entry, fn {field, key}, e ->
      case values[key] do
        nil -> e
        value -> Keyword.put(e, field, value)
      end
    end)
  end

  @doc """
  Opens a tuning of `key` to `value` in `root` under `guard`
  (`"METRIC<=LIMIT"`) for `n` runs: `{:ok, event}`, or `{:error, reason}`.
  """
  def open(root, key, value, guard, n \\ 10) do
    with :ok <- known(key),
         {:ok, {metric, limit}} <- guard(guard),
         nil <- open_tuning(key) do
      old = setting(key)

      baseline =
        [root: root, since: DateTime.add(DateTime.utc_now(), -14, :day)]
        |> Score.all()
        |> Score.summary()
        |> Map.get(String.to_existing_atom(metric))

      Ash.create!(Setting, %{key: key, value: value}, action: :put)

      {:ok,
       record(root, "tuning", %{
         "key" => key,
         "old" => old,
         "new" => value,
         "metric" => metric,
         "limit" => limit,
         "runs" => n,
         "baseline" => baseline
       })}
    else
      %Event{} -> {:error, "#{key} has an open tuning; it ends kept or reverted first"}
      error -> error
    end
  end

  defp known(key) when key in @keys, do: :ok
  defp known(key), do: {:error, "no tunable key #{key}; known: #{Enum.join(@keys, ", ")}"}

  @doc "`\"METRIC<=LIMIT\"` as `{:ok, {metric, limit}}`, or `{:error, reason}`."
  def guard(text) do
    with [metric, limit] <- String.split(text, "<=", parts: 2),
         true <- metric in Score.figures(),
         {limit, ""} <- Float.parse(limit) do
      {:ok, {metric, limit}}
    else
      _ ->
        {:error,
         "the guard #{inspect(text)} is not METRIC<=LIMIT with METRIC one of #{Enum.join(Score.figures(), ", ")}"}
    end
  end

  @doc "Keeps or reverts each open tuning by the runs that read its value; the events it recorded."
  def check do
    for t <- open_tunings(), event = settle(t), do: event
  end

  defp settle(t) do
    runs =
      Loop
      |> Ash.Query.filter(
        repo_root == ^t.repo_root and outcome not in [:running, :waiting] and
          inserted_at >= ^t.inserted_at
      )
      |> Ash.read!()
      |> Enum.map(&Score.of/1)
      |> Enum.filter(&(&1.settings[t.data["key"]] == t.data["new"]))

    breach =
      Enum.find(runs, fn s ->
        case Score.metric(s, t.data["metric"]) do
          nil -> s.turns > 0 and s.landed == 0
          v -> v > t.data["limit"]
        end
      end)

    cond do
      breach ->
        restore(t.data["key"], t.data["old"])
        record(t.repo_root, "tuning_reverted", ended(t, length(runs), breach))

      length(runs) >= t.data["runs"] ->
        record(t.repo_root, "tuning_kept", ended(t, length(runs), nil))

      true ->
        nil
    end
  end

  defp ended(t, n, breach) do
    %{
      "key" => t.data["key"],
      "tuning" => t.seq,
      "runs" => n,
      "breach" =>
        breach && %{"loop" => breach.loop, "value" => Score.metric(breach, t.data["metric"])}
    }
  end

  @doc "A `tuning:<key>` finding for each key whose last tuning was reverted."
  def findings do
    for {key, e} <- last_by_key(), e.kind == "tuning_reverted" do
      b = e.data["breach"] || %{}

      %{
        key: "tuning:" <> key,
        cause: "the tuning of #{key} breached its guard and was reverted",
        evidence: "loop #{String.slice(b["loop"] || "", 0, 8)} scored #{b["value"]}",
        act: "read `mix lagrange.stand report --compare #{key}` before tuning #{key} again"
      }
    end
  end

  defp open_tuning(key), do: Enum.find(open_tunings(), &(&1.data["key"] == key))

  defp open_tunings, do: for({_key, %{kind: "tuning"} = e} <- last_by_key(), do: e)

  defp last_by_key do
    Event
    |> Ash.Query.filter(kind in ^@kinds)
    |> Ash.Query.sort(inserted_at: :asc, seq: :asc)
    |> Ash.read!()
    |> Map.new(&{&1.data["key"], &1})
  end

  defp setting(key) do
    case Setting |> Ash.Query.filter(key == ^key) |> Ash.read_one!() do
      nil -> nil
      s -> s.value
    end
  end

  defp restore(key, nil) do
    Setting
    |> Ash.Query.filter(key == ^key)
    |> Ash.bulk_destroy!(:destroy, %{}, return_errors?: true)
  end

  defp restore(key, old), do: Ash.create!(Setting, %{key: key, value: old}, action: :put)

  defp record(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)
end
