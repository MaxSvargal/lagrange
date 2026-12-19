defmodule Lagrange.Loop.HoldLift do
  @moduledoc """
  The lift condition of a change hold placed with `pause --change NAME
  --lifts COND` (`coding-loop/FR-547`): `landed:<change>`,
  `handed_back:<change>`, `at:<ISO 8601 time>` or `person:<text>`, and the
  watch's pass that lifts each hold whose condition is met.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Orchestrator}
  alias Lagrange.Loop.Steward.HoldEvents
  alias Lagrange.Loop.Store.Hold

  @forms "landed:<change>, handed_back:<change>, at:<ISO 8601 time> or person:<text>"

  @doc "`:ok` for a lift the loop can test or a person lifts, else the refusal naming the four forms."
  @spec parse(String.t()) :: :ok | {:error, String.t()}
  def parse(cond) do
    case String.split(cond, ":", parts: 2) do
      [form, name] when form in ["landed", "handed_back"] and name != "" ->
        if String.match?(name, ~r/^[a-z0-9][a-z0-9-]*$/), do: :ok, else: refuse(cond)

      ["at", time] ->
        if match?({:ok, _, _}, DateTime.from_iso8601(time)), do: :ok, else: refuse(cond)

      ["person", text] when text != "" ->
        :ok

      _ ->
        refuse(cond)
    end
  end

  defp refuse(cond),
    do: {:error, "the lift #{inspect(cond)} is not one the loop understands; give #{@forms}"}

  @doc "Whether `lifts` is one of the four forms."
  @spec condition?(String.t()) :: boolean()
  def condition?(lifts), do: parse(lifts) == :ok

  @doc """
  Lifts with `lifted_by: watch` each active hold of `root` whose condition
  is met: a `landed:` change archived on `base`, a `handed_back:` change
  whose ledger `lane` entry is `handed_back`, an `at:` time passed by
  `:now`. A hold not mirrored from a file that waits for `on-base:` or
  `archived:` events (`HoldEvents.of/1`, its free text included) is lifted
  once all are met, `lifted_by` naming them; otherwise its event's value
  read is kept. Returns the holds lifted.
  """
  @spec lift(Path.t(), String.t(), keyword()) :: [struct()]
  def lift(root, base, opts \\ []) do
    retired()
    now = opts[:now] || DateTime.utc_now()

    holds =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(repo_root == ^root and by != "file")
      |> Ash.read!()

    if holds == [] do
      []
    else
      met =
        if Enum.any?(holds, &condition?(&1.lifts)),
          do: met(root, base, now),
          else: fn _ -> false end

      read = HoldEvents.reader(root, base)

      Enum.flat_map(holds, fn hold ->
        cond do
          condition?(hold.lifts) ->
            if met.(hold.lifts),
              do: [Ash.update!(hold, %{lifted_by: "watch"}, action: :lift)],
              else: []

          (events = HoldEvents.of(hold)) != [] ->
            on_events(hold, events, read)

          true ->
            []
        end
      end)
    end
  end

  @doc """
  Lifts with `lifted_by: platform` every active hold of a kind nothing places
  any more, the landing hold `landing:` (`coding-loop/FR-10027`).
  """
  @spec retired() :: Ash.BulkResult.t()
  def retired do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(like(target, "landing:%"))
    |> Ash.bulk_update!(:lift, %{lifted_by: "platform"},
      strategy: [:atomic, :stream],
      return_errors?: true
    )
  end

  defp on_events(hold, events, read) do
    values = Enum.map(events, read)

    if Enum.all?(values, &match?({:met, _}, &1)),
      do: [Ash.update!(hold, %{lifted_by: "watch: " <> Enum.join(events, " ")}, action: :lift)],
      else: seen(hold, values)
  end

  defp seen(%{event: event, event_value: last} = hold, [{_, value}])
       when is_binary(event) and value != last do
    Ash.update!(hold, %{event_value: value}, action: :read_event)
    []
  end

  defp seen(_hold, _values), do: []

  defp met(root, base, now) do
    archived = archived(root, base)

    handed_back =
      for %{state: "handed_back", key: key} <- Orchestrator.list(root, kind: "lane"), do: key

    fn
      "landed:" <> change ->
        Enum.any?(archived, &(&1 == change or String.ends_with?(&1, "-" <> change)))

      "handed_back:" <> change ->
        change in handed_back

      "at:" <> time ->
        DateTime.compare(elem(DateTime.from_iso8601(time), 1), now) != :gt

      _ ->
        false
    end
  end

  defp archived(root, base) do
    case Git.run(root, ["ls-tree", "--name-only", "#{base}:openspec/changes/archive"]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end

  @doc """
  Records the reason a `resume` gave for lifting `count` holds of `target`
  in `root` (`coding-loop/FR-2065`): one `hold_lifted` event whose payload
  carries the target, who lifted and the reason. A resume with no reason
  records nothing.
  """
  @spec record(Path.t(), String.t(), String.t(), String.t() | nil, non_neg_integer()) :: :ok
  def record(_root, _target, _by, nil, _count), do: :ok

  def record(root, target, by, reason, count) do
    Ash.create!(
      Lagrange.Loop.Store.Event,
      %{
        repo_root: root,
        change: change_of(target),
        kind: "hold_lifted",
        data: %{"target" => target, "by" => by, "reason" => reason, "count" => count}
      },
      action: :record
    )

    :ok
  end

  defp change_of("change:" <> change), do: change
  defp change_of(_target), do: nil

  @doc """
  The last `limit` lifts `record/5` kept in `root`, newest first, each
  `  TARGET: lifted by BY AGE ago: REASON` (`coding-loop/FR-2065`).
  """
  @spec lines(Path.t(), pos_integer()) :: [String.t()]
  def lines(root, limit \\ 5) do
    Lagrange.Loop.Store.Event
    |> Ash.Query.filter(repo_root == ^root and kind == "hold_lifted")
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(limit)
    |> Ash.read!()
    |> Enum.map(fn %{data: d, inserted_at: at} ->
      "  #{d["target"]}: lifted by #{d["by"]} #{age(at)} ago: #{d["reason"]}"
    end)
  end

  @doc "The age of `at` by `now`, in minutes, hours or days."
  @spec age(DateTime.t(), DateTime.t()) :: String.t()
  def age(at, now \\ DateTime.utc_now()) do
    minutes = max(div(DateTime.diff(now, at), 60), 0)

    cond do
      minutes < 60 -> "#{minutes}m"
      minutes < 24 * 60 -> "#{div(minutes, 60)}h"
      true -> "#{div(minutes, 24 * 60)}d"
    end
  end
end
