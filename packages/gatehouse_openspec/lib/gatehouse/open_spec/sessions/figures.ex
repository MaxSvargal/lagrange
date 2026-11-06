defmodule Gatehouse.OpenSpec.Sessions.Figures do
  @moduledoc """
  The events one agent read by `Gatehouse.OpenSpec.Sessions.Transcript`
  gives: an `agent_usage` delta for the messages past those already
  recorded, priced from the dated table (`coding-loop/FR-168`); an
  `agent_reliability` event per message count (`coding-loop/FR-170`); and
  a person `wait` per answered question of a top-level session
  (`coding-loop/FR-169`). Each comes with the id that keeps it unique.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Events

  @kinds ~w(input cache_write cache_read output)
  @price_keys %{
    "input" => :input,
    "cache_write" => :cache_write,
    "cache_read" => :cache_read,
    "output" => :output
  }

  @doc """
  The events of `agent` as `{kind, data, meta}`, where meta holds the
  event's `id`, `model`, `effort` and `at`. `seen` is the message count the
  agent's usage events hold; `prices` is `{table, as_of}`; `sends` the
  `SendMessage` times per agent; `reported` the lanes with a
  `lane_reported` event.
  """
  @spec events(map(), non_neg_integer(), {map(), String.t() | nil}, map(), MapSet.t()) ::
          [{String.t(), map(), map()}]
  def events(agent, seen, prices, sends, reported) do
    usage =
      case delta(agent, seen, prices) do
        nil -> []
        event -> [event]
      end

    usage ++ [reliability(agent, sends, reported)] ++ waits(agent)
  end

  # The event for the messages past the `seen` an agent's events hold, or
  # nil when there are none.
  defp delta(agent, seen, {table, as_of}) do
    case Enum.drop(agent.order, seen) do
      [] ->
        nil

      ids ->
        records = Enum.map(ids, &agent.messages[&1])

        tokens =
          Map.new(
            @kinds,
            &{&1, records |> Enum.map(fn r -> count(r.usage, &1) end) |> Enum.sum()}
          )

        model = top_model(records)
        times = fn key -> records |> Enum.map(&Map.get(&1, key)) |> Enum.reject(&is_nil/1) end

        data =
          Map.merge(tokens, %{
            "agent" => agent.id,
            "parent" => agent.parent,
            "messages" => length(ids),
            "seen" => seen + length(ids),
            "usd" => usd(tokens, table[model]),
            "prices_as_of" => as_of,
            "tool_uses" => records |> Enum.map(&MapSet.size(&1.tools)) |> Enum.sum(),
            "first" => Enum.min(times.(:first), fn -> nil end),
            "last" => Enum.max(times.(:last), fn -> nil end),
            "finished" => agent.finished
          })

        {"agent_usage", data,
         meta({"agent_usage", agent.id, seen + length(ids)}, records, data["last"])}
    end
  end

  # One per agent and message count, so a grown agent adds a newer one;
  # readers take each agent's last.
  defp reliability(agent, sends, reported) do
    records = Enum.map(agent.order, &agent.messages[&1])
    last = List.last(records)
    {resumes, nudges} = resumes_and_nudges(agent, Map.get(sends, agent.id, []))

    data = %{
      "agent" => agent.id,
      "parent" => agent.parent,
      "seen" => length(agent.order),
      "finished" => agent.finished,
      "handback_failed" => handback_failed(agent, last, reported),
      "resumes" => resumes,
      "nudges" => nudges,
      "questions" => agent.asks + if(last != nil and last.question?, do: 1, else: 0),
      "never_ask" => agent.never_ask,
      "stalls" => agent.stalls
    }

    {"agent_reliability", data,
     meta({"agent_reliability", agent.id, length(agent.order)}, records, last && last.last)}
  end

  # A subagent that finished with no text in its last message, or in a
  # lane with a lane file and no `lane_reported` event; a top-level
  # session by the lane alone; a running subagent not yet.
  defp handback_failed(%{kind: :subagent, finished: true} = agent, last, reported),
    do: last == nil or not last.text? or unreported?(agent, reported)

  defp handback_failed(%{kind: :subagent}, _last, _reported), do: nil
  defp handback_failed(agent, _last, reported), do: unreported?(agent, reported)

  defp unreported?(agent, reported),
    do: agent.lane_file? and not MapSet.member?(reported, agent.branch)

  # A message sent after the agent's last line, or when that line ended its
  # turn, resumes it; one sent while it ran nudges it.
  defp resumes_and_nudges(agent, times) do
    timeline = Enum.filter(agent.timeline, &is_integer(elem(&1, 0)))

    Enum.reduce(times, {0, 0}, fn at, {resumes, nudges} ->
      before = timeline |> Enum.filter(&(elem(&1, 0) <= at)) |> List.last()
      later? = Enum.any?(timeline, &(elem(&1, 0) > at))

      case before do
        nil -> {resumes, nudges}
        {_at, final?} when final? or not later? -> {resumes + 1, nudges}
        _ -> {resumes, nudges + 1}
      end
    end)
  end

  defp waits(%{kind: :session} = agent) do
    records = Enum.map(agent.order, &agent.messages[&1])

    for {tool, ms, at} <- agent.waits,
        do:
          {"wait", %{"on" => "person", "ms" => ms, "agent" => agent.id},
           meta({"wait", agent.id, tool}, records, at)}
  end

  defp waits(_agent), do: []

  defp meta(key, records, at),
    do: %{
      id: Events.id(key),
      model: top_model(records),
      effort: top(Enum.map(records, & &1.effort)),
      at: at
    }

  defp count(usage, "input"), do: usage["input_tokens"] || 0
  defp count(usage, "cache_write"), do: usage["cache_creation_input_tokens"] || 0
  defp count(usage, "cache_read"), do: usage["cache_read_input_tokens"] || 0
  defp count(usage, "output"), do: usage["output_tokens"] || 0

  # The model with the most output tokens.
  defp top_model(records) do
    records
    |> Enum.group_by(& &1.model, &count(&1.usage, "output"))
    |> Enum.max_by(fn {_model, outputs} -> Enum.sum(outputs) end, fn -> {nil, []} end)
    |> elem(0)
  end

  defp top(values) do
    case values
         |> Enum.reject(&is_nil/1)
         |> Enum.frequencies()
         |> Enum.max_by(&elem(&1, 1), fn -> nil end) do
      {value, _} -> value
      nil -> nil
    end
  end

  # USD per million tokens of each kind; nil unless the row prices all four.
  defp usd(tokens, %{} = row) do
    prices = for kind <- @kinds, do: {tokens[kind], Map.get(row, @price_keys[kind])}

    if Enum.all?(prices, fn {_n, price} -> is_number(price) end),
      do: Float.round(Enum.sum(for {n, price} <- prices, do: n * price) / 1_000_000, 8),
      else: nil
  end

  defp usd(_tokens, nil), do: nil
end
