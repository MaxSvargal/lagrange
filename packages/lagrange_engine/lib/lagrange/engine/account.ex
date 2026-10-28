defmodule Lagrange.Engine.Account do
  @moduledoc """
  One invocation's account, read off its own lines (`agents/FR-290`): the
  arguments `Stage.:record_account` sums.

  Pure. The `result` line gives tokens, cost, turns and duration; the lines
  before it give the invocation's own assistant messages and tool calls, and
  the calls of each tool (`agents/FR-292/S4`). No
  `result` line gives `reported: false` and what the lines did show.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Harness.Wire

  @envelope "StructuredOutput"

  @doc """
  Adds one invocation's account to its stage. Never raises and never fails
  the stage: a write that cannot be made is logged.

  A launch that never happened (a refusal or error with no lines) records
  nothing: there was no invocation to account for.
  """
  @spec record(Context.t(), term(), keyword()) :: :ok
  def record(context, result, call \\ [])

  def record(%Context{stage: %{id: id}, scope: scope}, result, call) when is_binary(id) do
    case lines(result) do
      nil ->
        release(id, Keyword.get(call, :reserved_usd))

      lines ->
        figures = from_lines(lines)
        :ok = trace(figures)
        report = Map.merge(figures, identity(call))

        with {:ok, stage} <- Lagrange.Engine.get_stage(id, scope: scope),
             {:ok, _stage} <- Lagrange.Engine.record_account(stage, report, scope: scope) do
          :ok
        else
          {:error, reason} -> warn(id, inspect(reason))
        end
    end
  rescue
    error -> warn(id, Exception.message(error))
  catch
    kind, reason -> warn(id, "#{inspect(kind)} #{inspect(reason)}")
  end

  def record(_context, _result, _call), do: :ok

  defp identity(call) do
    %{
      executor_id: Lagrange.Engine.Executors.Model.executor_id(),
      version: Lagrange.Engine.Executors.Model.version(),
      operation: Keyword.get(call, :operation, :execute),
      request_key: Keyword.get(call, :request_key),
      recording_id: Keyword.get(call, :recording_id),
      origin: Keyword.get(call, :origin),
      started_at: Keyword.get(call, :started_at),
      reserved_usd: Keyword.get(call, :reserved_usd)
    }
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
  end

  # A call that never launched spent nothing: its reservation settles at 0.
  defp release(_id, nil), do: :ok

  defp release(id, reserved) do
    with {:ok, stage} <- Lagrange.Engine.get_stage(id, authorize?: false),
         {:ok, run} <- Ash.get(Lagrange.Engine.Run, stage.run_id, authorize?: false),
         {:ok, _run} <- Lagrange.Engine.Budget.settle(run, stage, reserved, Decimal.new(0)) do
      :ok
    else
      {:error, reason} -> warn(id, inspect(reason))
    end
  end

  defp lines({:ok, %{events: events}}) when is_list(events), do: events
  defp lines({:interrupted, _reason, events}) when is_list(events), do: events
  defp lines(_never_launched), do: nil

  # The call's GenAI usage, on its `lagrange.model.delegated_cli` span.
  defp trace(figures) do
    %{
      "gen_ai.usage.input_tokens" => figures[:input_tokens],
      "gen_ai.usage.output_tokens" => figures[:output_tokens]
    }
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
    |> Lagrange.Tracing.set_attributes()
  end

  defp warn(id, why) do
    Logger.warning("agents: stage #{id} could not record its account: " <> why)
    :ok
  end

  @doc "The `:record_account` arguments for one invocation's lines."
  @spec from_lines([map() | struct()]) :: map()
  def from_lines(lines) when is_list(lines) do
    raws = Enum.map(lines, &Wire.raw/1)
    uses = tool_uses(raws)

    seen = %{
      tool_calls: length(uses),
      tools: tools(uses),
      assistant_messages: assistant_messages(raws)
    }

    case Wire.result(lines) do
      nil ->
        Map.put(seen, :reported, false)

      result ->
        raw = Wire.raw(result)
        usage = if is_map(raw["usage"]), do: raw["usage"], else: %{}

        Map.merge(seen, %{
          reported: true,
          session_id: raw["session_id"] || Enum.find_value(raws, &Wire.session_id/1),
          input_tokens: int(usage["input_tokens"]),
          output_tokens: int(usage["output_tokens"]),
          cache_read_tokens: int(usage["cache_read_input_tokens"]),
          cache_write_tokens: int(usage["cache_creation_input_tokens"]),
          cost_usd: cost(raw["total_cost_usd"]),
          turns: int(raw["num_turns"]),
          duration_ms: int(raw["duration_ms"])
        })
    end
  end

  # One assistant message can arrive as several lines, one per content block,
  # under one message id.
  defp assistant_messages(raws) do
    raws
    |> Enum.filter(&(&1["type"] == "assistant"))
    |> Enum.uniq_by(fn raw -> get_in(raw, ["message", "id"]) || make_ref() end)
    |> length()
  end

  defp tool_uses(raws) do
    raws
    |> Enum.filter(&(&1["type"] == "assistant"))
    |> Enum.flat_map(fn raw ->
      case get_in(raw, ["message", "content"]) do
        content when is_list(content) ->
          for %{"type" => "tool_use", "id" => id} = use <- content, do: {id, use["name"]}

        _none ->
          []
      end
    end)
    |> Enum.uniq_by(&elem(&1, 0))
  end

  # The reply envelope is how a role answers, not a tool it chose to call.
  defp tools(uses) do
    for {_id, name} when is_binary(name) and name != @envelope <- uses,
        reduce: %{} do
      acc -> Map.update(acc, name, 1, &(&1 + 1))
    end
  end

  defp int(n) when is_integer(n), do: n
  defp int(n) when is_float(n), do: round(n)
  defp int(_none), do: nil

  defp cost(n) when is_integer(n), do: Decimal.new(n)
  defp cost(n) when is_float(n), do: Decimal.from_float(n)
  defp cost(_none), do: nil
end
