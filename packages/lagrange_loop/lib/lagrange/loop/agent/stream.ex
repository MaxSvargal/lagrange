defmodule Lagrange.Loop.Agent.Stream do
  @moduledoc """
  What the agent CLI's `stream-json` events say about a turn
  (`coding-loop/FR-022`, `coding-loop/FR-052`): each model call's usage,
  read once per call (`coding-loop/FR-376`), the peak context (input, cache-creation and
  cache-read tokens of one call, never the `result` event's sum), the
  tool calls, the tokens before the first file edit, a compaction, and
  the `result` event.
  """
  @moduledoc tier: :internal

  @edits ~w(Edit Write MultiEdit NotebookEdit)
  @writes ~r/\bgit\b[^;&|]*\bcommit\b|\btask_commit\b|\bsed\s+(-[a-zA-Z]*\s+)*-[a-zA-Z]*i|\bperl\s+-[a-zA-Z]*i/

  @doc "The model calls of `events`, in order, each with its usage and its context."
  @spec calls([map()]) :: [map()]
  def calls(events) do
    {order, by_key} =
      Enum.reduce(events, {[], %{}}, fn
        %{"type" => "assistant", "message" => %{"id" => id, "usage" => usage} = message} = event,
        {order, by_key} ->
          key = key(id, usage)
          order = if Map.has_key?(by_key, key), do: order, else: [key | order]
          previous = Map.get(by_key, key, %{tools: []})
          tools = previous.tools ++ tool_uses(message)

          {order,
           Map.put(by_key, key, %{
             id: id,
             usage: usage,
             model: message["model"] || previous[:model],
             parent: event["parent_tool_use_id"] || previous[:parent],
             tools: Enum.uniq_by(tools, & &1["id"])
           })}

        _event, acc ->
          acc
      end)

    for key <- Enum.reverse(order),
        %{id: id, usage: usage, tools: tools, model: model, parent: parent} = by_key[key] do
      input = usage["input_tokens"] || 0
      creation = usage["cache_creation_input_tokens"] || 0
      read = usage["cache_read_input_tokens"] || 0
      {write_5m, write_1h} = ttl_split(usage)

      %{
        id: id,
        model: model,
        parent: parent,
        input: input,
        cache_creation: creation,
        cache_write_5m: write_5m,
        cache_write_1h: write_1h,
        cache_read: read,
        output: usage["output_tokens"] || 0,
        context: input + creation + read,
        tools: Enum.map(tools, & &1["name"])
      }
    end
  end

  @doc """
  The call one event belongs to, as `{key, usage}`: `usage` holds the call's `key`,
  `input`, `cache_creation`, `cache_read` and `output` tokens and its
  `context` (the first three), and the key is the message id with the
  three input figures (`coding-loop/FR-376`). The CLI
  streams one event per content block, so the events of one call share a
  key, and it reuses a message id across the calls of a turn, whose
  figures differ; `nil` for any other event.
  """
  @spec call(map()) :: {key(), map()} | nil
  def call(%{"type" => "assistant", "message" => %{"usage" => usage} = message}) do
    {_id, input, creation, read} = key = key(message["id"], usage)
    {write_5m, write_1h} = ttl_split(usage)

    {key,
     %{
       key: key,
       model: message["model"],
       input: input,
       cache_creation: creation,
       cache_write_5m: write_5m,
       cache_write_1h: write_1h,
       cache_read: read,
       output: usage["output_tokens"] || 0,
       context: input + creation + read,
       progress: Enum.any?(tool_uses(message), &progress?/1)
     }}
  end

  def call(_event), do: nil

  @doc """
  Whether a tool use moves the task (`coding-loop/FR-1650`): an edit tool, or
  a Bash command that commits or edits files in place.
  """
  @spec progress?(map()) :: boolean()
  def progress?(%{"name" => name}) when name in @edits, do: true

  def progress?(%{"name" => "Bash", "input" => %{"command" => command}}) when is_binary(command),
    do: Regex.match?(@writes, command)

  def progress?(_use), do: false

  @typedoc "One model call's identity: its message id, input, cache-creation and cache-read tokens."
  @type key ::
          {String.t() | nil, non_neg_integer(), non_neg_integer(), non_neg_integer()}

  # A call's cache writes by TTL; what the usage does not split is priced as
  # one-hour writes, the dearer rate (`coding-loop/FR-2166`).
  defp ttl_split(usage) do
    ttl = if is_map(usage["cache_creation"]), do: usage["cache_creation"], else: %{}
    five = ttl["ephemeral_5m_input_tokens"] || 0
    hour = ttl["ephemeral_1h_input_tokens"] || 0
    {five, hour}
  end

  defp key(id, usage),
    do:
      {id, usage["input_tokens"] || 0, usage["cache_creation_input_tokens"] || 0,
       usage["cache_read_input_tokens"] || 0}

  @doc "The largest context of one call in `events`, `0` when none reported usage."
  @spec peak([map()]) :: non_neg_integer()
  def peak(events),
    do:
      events
      |> calls()
      |> Enum.reject(& &1.parent)
      |> Enum.map(& &1.context)
      |> Enum.max(fn -> 0 end)

  @doc "The turn's figures: usage summed over its calls with the cache writes by TTL, the first call's cache read and write and the limit readings (`coding-loop/FR-2106`), cost, tool calls and messages, tool wait, refused waits and polls (`coding-loop/FR-484`), ramp-up, the round of the first edit (`coding-loop/FR-2068`) and compaction."
  @spec figures([map()], Lagrange.Loop.Weights.t(), Lagrange.Loop.Prices.t()) :: map()
  def figures(
        events,
        weights \\ Lagrange.Loop.Weights.defaults(),
        prices \\ Lagrange.Loop.Prices.defaults()
      ) do
    all_calls = calls(events)
    {scout, calls} = Enum.split_with(all_calls, & &1.parent)
    result = result(events) || %{}
    sum = fn key -> calls |> Enum.map(&Map.fetch!(&1, key)) |> Enum.sum() end
    waits = Lagrange.Loop.TurnWaits.counts(events)

    output =
      case result["usage"] do
        %{"output_tokens" => n} when is_integer(n) -> n
        _ -> sum.(:output)
      end

    counts = %{
      input: sum.(:input),
      cache_creation: sum.(:cache_creation),
      cache_write_1h: sum.(:cache_write_1h),
      cache_read: sum.(:cache_read),
      output: output
    }

    first = List.first(calls) || %{cache_read: 0, cache_creation: 0}

    priced = cost(events, all_calls, calls, output, prices)

    counts
    |> Map.merge(priced)
    |> Map.merge(scout_figures(scout, weights))
    |> Map.merge(%{
      weighted: Lagrange.Loop.Weights.weigh(counts, weights),
      calls: length(calls),
      cache_write_5m: sum.(:cache_write_5m),
      first_read: first.cache_read,
      first_write: first.cache_creation,
      readings: readings(events),
      start_context: Enum.find_value(calls, & &1.context),
      peak: peak(events),
      cost_usd: result["total_cost_usd"],
      tool_calls: calls |> Enum.map(&length(&1.tools)) |> Enum.sum(),
      tool_messages: Enum.count(calls, &(&1.tools != [])),
      tool_wait_ms: tool_wait(result),
      refused_waits: waits.refused_waits,
      polls: waits.polls,
      before_first_edit:
        calls
        |> before_first_edit()
        |> Enum.map(&Lagrange.Loop.Weights.weigh(&1, weights))
        |> Enum.sum(),
      before_first_edit_raw:
        calls |> before_first_edit() |> Enum.map(&(&1.context + &1.output)) |> Enum.sum(),
      edited: Enum.any?(calls, &edits?/1),
      first_edit_round: first_edit_round(calls),
      compacted: Enum.any?(events, &compaction?/1),
      usage_reported: calls != []
    })
  end

  # Each call priced by its own model (`coding-loop/FR-2166`): a call with no
  # model by the turn's entry model, `<synthetic>` at 0, an unmatched model
  # counted in `cost_unpriced_tokens`; the output the result reports beyond the
  # calls' sum priced at the entry model's output price. Then the check against
  # the CLI's own figure (`coding-loop/FR-2167`).
  defp cost(events, all_calls, calls, output, prices) do
    entry = entry_model(events, calls)

    {usd, unpriced} =
      Enum.reduce(all_calls, {0.0, 0}, fn call, {usd, unpriced} ->
        case call.model || entry do
          "<synthetic>" ->
            {usd, unpriced}

          model ->
            case Lagrange.Loop.Prices.price(prices, model, call.context) do
              nil -> {usd, unpriced + call.context + call.output}
              p -> {usd + Lagrange.Loop.Prices.cost(p, one_hour(call)), unpriced}
            end
        end
      end)

    {usd, unpriced} =
      Enum.reduce(shortfalls(events, all_calls, calls, output, entry), {usd, unpriced}, fn
        {_model, 0}, acc ->
          acc

        {model, short}, {usd, unpriced} ->
          case Lagrange.Loop.Prices.price(prices, model, 0) do
            nil -> {usd, unpriced + short}
            p -> {usd + short * p.output / 1_000_000, unpriced}
          end
      end)

    usd = Float.round(usd, 10)
    cli = for %{"type" => "result", "total_cost_usd" => n} <- events, is_number(n), do: n

    gap =
      with true <- unpriced == 0 and cli != [],
           total = Enum.sum(cli),
           true <- abs(total - usd) > 0.05 * max(total, usd) do
        %{"computed" => usd, "cli" => total}
      else
        _ -> nil
      end

    %{cost: usd, cost_unpriced_tokens: unpriced, cost_gap: gap}
  end

  # Output the stream under-reports, per model. The result's `modelUsage` names
  # each model's billed output (the scout's too, recorded stream
  # `scout_call.jsonl`); each model's excess over its calls' sum is priced at its
  # own output price. Without `modelUsage`, the result's usage output beyond the
  # coder's calls goes to the entry model.
  defp shortfalls(events, all_calls, calls, output, entry) do
    billed =
      Enum.reduce(events, %{}, fn
        %{"type" => "result", "modelUsage" => mu}, acc when is_map(mu) ->
          Enum.reduce(mu, acc, fn {model, u}, acc ->
            n = if is_map(u) and is_integer(u["outputTokens"]), do: u["outputTokens"], else: 0
            Map.update(acc, model, n, &(&1 + n))
          end)

        _, acc ->
          acc
      end)

    if billed == %{} do
      [{entry, max(output - (calls |> Enum.map(& &1.output) |> Enum.sum()), 0)}]
    else
      streamed =
        Enum.reduce(all_calls, %{}, fn c, acc ->
          Map.update(acc, c.model || entry, c.output, &(&1 + c.output))
        end)

      for {model, n} <- billed, do: {model, max(n - Map.get(streamed, model, 0), 0)}
    end
  end

  # Cache writes the usage does not split by TTL are priced as one-hour writes.
  defp one_hour(call) do
    unsplit = max(call.cache_creation - call.cache_write_5m - call.cache_write_1h, 0)
    %{call | cache_write_1h: call.cache_write_1h + unsplit}
  end

  # The scout's calls (`coding-loop/FR-2161`): those of events that carry a
  # parent tool use id, summed apart from the coder's. The result's usage
  # holds the coder's tokens alone (recorded stream `scout_call.jsonl`, CLI
  # 2.1.340), so the coder's figures are the main chain's calls as reported.
  defp scout_figures(scout, weights) do
    sum = fn key -> scout |> Enum.map(&Map.fetch!(&1, key)) |> Enum.sum() end

    counts = %{
      input: sum.(:input),
      cache_creation: sum.(:cache_creation),
      cache_write_1h: sum.(:cache_write_1h),
      cache_read: sum.(:cache_read),
      output: sum.(:output)
    }

    %{
      scout_calls: length(scout),
      scout_input: counts.input,
      scout_cache_creation: counts.cache_creation,
      scout_cache_write_5m: sum.(:cache_write_5m),
      scout_cache_write_1h: counts.cache_write_1h,
      scout_cache_read: counts.cache_read,
      scout_output: counts.output,
      scout_weighted: Lagrange.Loop.Weights.weigh(counts, weights),
      scout_over_100k: Enum.count(scout, &(&1.context > 100_000))
    }
  end

  defp entry_model(events, calls) do
    Enum.find_value(events, fn
      %{"type" => "system", "subtype" => "init", "model" => m} when is_binary(m) -> m
      _ -> nil
    end) || Enum.find_value(calls, &(&1.model not in [nil, "<synthetic>"] && &1.model))
  end

  # The turn's time outside model calls (`coding-loop/FR-482`): the result's
  # `duration_ms` less its `duration_api_ms`, floored at 0; nil when either
  # is missing, so an older stream reads as unknown, not as no wait.
  defp tool_wait(%{"duration_ms" => all, "duration_api_ms" => api})
       when is_number(all) and is_number(api),
       do: max(round(all - api), 0)

  defp tool_wait(_result), do: nil

  @doc "Each `rate_limit_event` of `events` as `%{window, status, utilization, resets_at}`, once."
  @spec readings([map()]) :: [map()]
  def readings(events) do
    for %{"type" => "rate_limit_event", "rate_limit_info" => %{} = info} <- events, uniq: true do
      %{
        "window" => info["rateLimitType"],
        "status" => info["status"],
        "utilization" => info["utilization"],
        "resets_at" => info["resetsAt"]
      }
    end
  end

  @doc "The `result` event of `events`, or `nil`."
  @spec result([map()]) :: map() | nil
  def result(events), do: Enum.find(events, &match?(%{"type" => "result"}, &1))

  @doc "Whether `events` end in the agent CLI's error for want of a sign-in."
  @spec not_signed_in?([map()]) :: boolean()
  def not_signed_in?(events) do
    case result(events) do
      %{"is_error" => true} = result ->
        String.contains?(result["result"] || "", "Not logged in") or
          Enum.any?(events, &(&1["error"] == "authentication_failed"))

      _ ->
        false
    end
  end

  @no_egress ~r/request blocked before it reached|network[^.]{0,80}(isn't|is not) allowed|ECONNREFUSED|connection refused|ENOTFOUND|EAI_AGAIN|getaddrinfo|unable to connect to (the )?api|connection error|proxy[^.]{0,40}(refused|failed|denied|error)|tunneling socket/i

  @doc """
  The API error that ended the turn `events` before any tool call because the
  machine reached no API (`coding-loop/FR-2135`): a blocked network, a refused
  connection, a failed name lookup or a refusing proxy; `nil` otherwise. Its
  words come from an error `result` event or a text that starts `API Error`.
  """
  @spec no_egress([map()]) :: String.t() | nil
  def no_egress(events) do
    if Enum.all?(calls(events), &(&1.tools == [])) do
      result = result(events) || %{}
      error? = result["is_error"] == true

      [{result["result"], error?} | Enum.map(assistant_texts(events), &{&1, false})]
      |> Enum.find_value(fn
        {text, error?} when is_binary(text) ->
          if (error? or String.starts_with?(text, "API Error")) and
               Regex.match?(@no_egress, text),
             do: text

        _ ->
          nil
      end)
    end
  end

  defp assistant_texts(events) do
    for %{"type" => "assistant", "message" => %{"content" => content}} <- events,
        is_list(content),
        %{"type" => "text", "text" => text} when is_binary(text) <- content,
        do: text
  end

  @billing "Claude Code can['’]t use your Claude subscription"
  @refusal ~r/\A\s*(#{@billing}|You['’]ve hit (your|the Claude) [^.\n]{0,30}?limit\b|(5-hour|weekly|usage) limit reached\s*(\||\z))/iu

  @doc """
  The usage or rate limit that refused the turn `events` end, or `nil`:
  `%{kind:, family:, resets_at:, source:, text:}` with `kind` `:quota` for a weekly
  limit and `:rate_limit` for any other, `family` the model family its
  rate-limit type names through `Lagrange.Models.limit_family/1` or `nil` for
  a whole-account limit (`coding-loop/FR-2184`), `resets_at` in epoch seconds or
  `nil`, `source` `:event` for a rejected `rate_limit_event` and `:text` for
  a result message alone, and the refusal's words (`coding-loop/FR-2168`).
  A result not marked an error is a refusal only when it opens with the CLI's
  own limit line or billing refusal, the latter `:quota` (`coding-loop/FR-013`).
  """
  @spec limit([map()]) :: map() | nil
  def limit(events) do
    rejected =
      Enum.find_value(events, fn
        %{"type" => "rate_limit_event", "rate_limit_info" => %{"status" => "rejected"} = info} ->
          info

        _ ->
          nil
      end)

    result = result(events)
    text = if is_map(result) and is_binary(result["result"]), do: result["result"]

    case {rejected, result} do
      {%{} = info, _} ->
        %{
          kind: kind(info["rateLimitType"]),
          family: family(info["rateLimitType"]),
          resets_at: info["resetsAt"],
          source: :event,
          text: text || "rate limit rejected (#{info["rateLimitType"]})"
        }

      {nil, %{}} when is_binary(text) ->
        if Regex.match?(@refusal, text) or
             (result["is_error"] == true and Regex.match?(limit_words(), text)),
           do: %{
             kind: kind(text),
             family: nil,
             resets_at: reset_in(text),
             source: :text,
             text: text
           }

      _ ->
        nil
    end
  end

  @doc "The words of the agent CLI's usage limit line, also read from a plain-text log."
  @spec limit_words() :: Regex.t()
  def limit_words, do: ~r/(hit|reached).{0,20}limit|limit reached|usage limit/i

  defp kind(text) when is_binary(text),
    do:
      if(Regex.match?(~r/seven_day|weekly|7-day|#{@billing}/iu, text),
        do: :quota,
        else: :rate_limit
      )

  defp kind(_), do: :rate_limit

  defp family(type) when is_binary(type) do
    case Lagrange.Models.limit_family(type) do
      :unknown -> nil
      family -> family
    end
  end

  defp family(_), do: nil

  defp reset_in(text) do
    case Regex.run(~r/\|(\d{10})\b/, text) do
      [_, epoch] -> String.to_integer(epoch)
      _ -> nil
    end
  end

  @doc """
  Whether `events` show the agent at work (`coding-loop/FR-2048`): a tool's
  progress or heartbeat, or a subagent's event.
  """
  @spec active?([map()]) :: boolean()
  def active?(events) do
    Enum.any?(
      events,
      &(&1["type"] == "tool_progress" or &1["heartbeat"] == true or
          is_binary(&1["parent_tool_use_id"]))
    )
  end

  @doc "The session id `events` name."
  @spec session_id([map()]) :: String.t() | nil
  def session_id(events), do: Enum.find_value(events, & &1["session_id"])

  defp before_first_edit(calls), do: Enum.take_while(calls, &(not edits?(&1)))

  defp edits?(call), do: Enum.any?(call.tools, &(&1 in @edits))

  defp first_edit_round(calls) do
    case Enum.find_index(calls, &edits?/1) do
      nil -> nil
      index -> index + 1
    end
  end

  defp compaction?(%{"type" => "system", "subtype" => "compact_boundary"}), do: true
  defp compaction?(_event), do: false

  defp tool_uses(%{"content" => content}) when is_list(content),
    do: Enum.filter(content, &match?(%{"type" => "tool_use"}, &1))

  defp tool_uses(_message), do: []
end
