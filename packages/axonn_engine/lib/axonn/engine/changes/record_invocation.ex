defmodule Axonn.Engine.Changes.RecordInvocation do
  @moduledoc """
  Records one executor call as an `Axonn.Engine.Invocation` row, the
  stage's account (`agents/FR-290`, `agents/FR-438`), on
  `Stage.:record_account`.

  ## A call's share

  The harness's `total_cost_usd` and `num_turns` are cumulative over a
  resumed session, and `usage` is not. So a call's cost and turns are the
  reported figure less the session's earlier figures in the run: the sum of
  its earlier rows plus what `account_sessions` held before rows existed.
  Turns are cross-checked against the call's own assistant messages, and the
  smaller is kept. Tokens, tool calls and duration are the call's own.

  A call with no `result` line records what it saw (its tool calls) and is
  `reported?: false`.

  The row and each tool's `StageToolCount` rows are written in the same
  transaction (`agents/FR-292/S4`).

  ## The report

  `report` is one of: a tool's report (`usage:`), a harness report
  (`result:` holding the raw `result` line, or `nil`), or the flat figures of
  `Axonn.Engine.Account.from_lines/1` with the call's identity. With no
  `report`, the action's own arguments are the flat figures of a harness call.
  """
  use Ash.Resource.Change

  require Ash.Query

  alias Axonn.Engine.Digest
  alias Axonn.Engine.Executors
  alias Axonn.Engine.Invocation
  alias Axonn.Engine.Stage
  alias Axonn.Engine.StageToolCount

  @own [:input_tokens, :output_tokens, :cache_read_tokens, :cache_write_tokens, :duration_ms]
  @figures [
    :reported,
    :session_id,
    :input_tokens,
    :output_tokens,
    :cache_read_tokens,
    :cache_write_tokens,
    :cost_usd,
    :turns,
    :assistant_messages,
    :tool_calls,
    :duration_ms,
    :tools
  ]

  @impl true
  def change(changeset, _opts, context) do
    changeset
    |> Ash.Changeset.before_action(fn changeset -> share(changeset) end)
    |> Ash.Changeset.after_action(fn changeset, stage ->
      with {:ok, stage} <- insert(changeset, stage, context),
           {:ok, stage} <- settle(changeset, stage) do
        count_tools(changeset, stage, context)
      end
    end)
  end

  # The call's reservation is replaced by what it cost, in this transaction
  # (`metering/FR-034`): its own share when reported, zero when its result
  # line names no cost (the ledger raises the run's spend if it shows more),
  # else the whole reservation, since an unreported call may have spent all of it.
  defp settle(changeset, stage) do
    case changeset.context[:settlement] do
      {%Decimal{} = reserved, actual} ->
        with {:ok, _run} <-
               Axonn.Engine.Budget.settle_run(stage.run_id, stage.id, reserved, actual) do
          {:ok, stage}
        end

      _unreserved ->
        {:ok, stage}
    end
  end

  defp share(changeset) do
    stage = current(changeset.data)
    call = call(changeset)
    figures = call.figures

    {cost, turns} =
      if figures.reported do
        earlier = earlier(stage, figures.session_id)

        {delta(decimal(figures.cost_usd), earlier.cost_usd),
         turns(figures.turns, earlier.turns, figures.assistant_messages)}
      else
        {nil, nil}
      end

    own = if figures.reported, do: Map.take(figures, @own), else: Map.new(@own, &{&1, nil})
    row = Map.merge(own, %{cost_usd: cost, turns: turns, tool_calls: figures.tool_calls})

    changeset
    |> Ash.Changeset.put_context(:invocation, Map.merge(call.identity, row))
    |> Ash.Changeset.put_context(:invocation_tools, figures.tools)
    |> release(stage, call.reserved, settled(figures.reported, cost))
  end

  defp settled(true, nil), do: Decimal.new(0)
  defp settled(true, cost), do: cost
  defp settled(false, _cost), do: nil

  defp release(changeset, _stage, nil, _cost), do: changeset

  defp release(changeset, stage, reserved, cost) do
    held = Map.get(stage, :reserved_usd) || Decimal.new(0)
    left = Decimal.max(Decimal.sub(held, reserved), 0)

    changeset
    |> Ash.Changeset.force_change_attribute(:reserved_usd, left)
    |> Ash.Changeset.put_context(:settlement, {reserved, cost || reserved})
  end

  # The stage's account as committed: the caller's struct may predate an
  # earlier call's write.
  #
  # ⚠️ `authorize?: false` reads the one row the caller is updating.
  defp current(stage) do
    Stage
    |> Ash.Query.filter(id == ^stage.id)
    |> Ash.Query.select([:id, :run_id, :reserved_usd])
    |> Ash.read_one!(authorize?: false)
    |> Kernel.||(stage)
  end

  defp insert(changeset, stage, context) do
    attrs =
      changeset.context
      |> Map.fetch!(:invocation)
      |> Map.merge(%{run_id: stage.run_id, stage_id: stage.id})

    opts = Ash.Context.to_opts(context, context: context.source_context)

    Invocation
    |> Ash.Changeset.for_create(:record, attrs, opts)
    |> Ash.create(opts)
    |> case do
      {:ok, _row} -> {:ok, stage}
      {:error, error} -> {:error, error}
    end
  end

  defp count_tools(changeset, stage, context) do
    inputs =
      for {tool, calls} <- changeset.context.invocation_tools,
          is_binary(tool) and is_integer(calls) and calls > 0 do
        %{run_id: stage.run_id, stage_id: stage.id, tool: tool, calls: calls}
      end

    if inputs == [] do
      {:ok, stage}
    else
      inputs
      |> Ash.bulk_create(StageToolCount, :record, bulk_opts(context))
      |> case do
        %Ash.BulkResult{status: :success} -> {:ok, stage}
        %Ash.BulkResult{errors: errors} -> {:error, errors}
      end
    end
  end

  # `Ash.Context.to_opts/2` alone drops `:tenant_id`, which the create policy
  # reads; pass `source_context` through whole.
  defp bulk_opts(context) do
    Ash.Context.to_opts(context,
      context: context.source_context,
      return_errors?: true,
      stop_on_error?: true
    )
  end

  defp call(changeset) do
    {identity, figures} =
      case Ash.Changeset.get_argument(changeset, :report) do
        nil -> {nil, Map.new(@figures, &{&1, Ash.Changeset.get_argument(changeset, &1)})}
        report -> {report, figures(report)}
      end

    figures =
      figures
      |> Map.update!(:reported, &(&1 != false))
      |> Map.update!(:tools, &(&1 || %{}))
      |> then(fn f -> %{f | tool_calls: f.tool_calls || tools_total(f.tools)} end)

    %{
      identity: identity(identity, figures),
      figures: figures,
      reserved: decimal(identity && get(identity, :reserved_usd))
    }
  end

  defp figures(report) do
    cond do
      is_map(get(report, :usage)) -> tool_figures(get(report, :usage))
      Map.has_key?(report, :result) or Map.has_key?(report, "result") -> harness(report)
      true -> Map.new(@figures, &{&1, get(report, &1)})
    end
  end

  defp tool_figures(usage) do
    @figures
    |> Map.new(&{&1, nil})
    |> Map.merge(%{
      reported: true,
      tool_calls: get(usage, :tool_calls),
      duration_ms: get(usage, :duration_ms),
      cost_usd: get(usage, :cost_usd),
      tools: %{}
    })
  end

  defp harness(report) do
    seen =
      @figures
      |> Map.new(&{&1, nil})
      |> Map.merge(%{
        session_id: get(report, :session_id),
        assistant_messages: get(report, :assistant_turns) || get(report, :assistant_messages),
        tool_calls: get(report, :tool_calls),
        tools: get(report, :tools)
      })

    case get(report, :result) do
      result when is_map(result) ->
        usage = if is_map(result["usage"]), do: result["usage"], else: %{}

        Map.merge(seen, %{
          reported: true,
          session_id: seen.session_id || result["session_id"],
          input_tokens: usage["input_tokens"],
          output_tokens: usage["output_tokens"],
          cache_read_tokens: usage["cache_read_input_tokens"],
          cache_write_tokens: usage["cache_creation_input_tokens"],
          cost_usd: result["total_cost_usd"],
          turns: result["num_turns"],
          duration_ms: result["duration_ms"]
        })

      _none ->
        %{seen | reported: false}
    end
  end

  defp identity(report, figures) do
    report = report || %{}
    executor_id = to_string(get(report, :executor_id) || Executors.Model.executor_id())
    version = to_string(get(report, :version) || Executors.Model.version())
    operation = to_string(get(report, :operation) || :execute)

    %{
      executor_id: executor_id,
      version: version,
      operation: operation,
      session_ref: figures.session_id,
      outcome: get(report, :outcome) || if(figures.reported, do: :ok, else: :failed),
      reported?: figures.reported,
      started_at: get(report, :started_at) || Axonn.Engine.Clock.now(),
      origin: origin(get(report, :origin)),
      recording_id: get(report, :recording_id),
      request_key:
        get(report, :request_key) ||
          Digest.canonical(%{
            executor_id: executor_id,
            version: version,
            operation: operation,
            session_id: figures.session_id
          })
    }
  end

  defp origin(origin) when origin in [:live, :replayed, :backfill], do: origin

  defp origin(origin) when origin in ["live", "replayed", "backfill"],
    do: String.to_existing_atom(origin)

  defp origin(_none), do: :live

  # The session's figures before this call: its earlier rows in the run,
  # plus what `account_sessions` held for it before rows existed.
  #
  # ⚠️ `authorize?: false` reads only rows of the run this stage belongs to,
  # which the caller was already authorized to update.
  defp earlier(_stage, nil), do: %{cost_usd: nil, turns: nil}

  defp earlier(stage, session) do
    rows =
      Invocation
      |> Ash.Query.filter(run_id == ^stage.run_id and session_ref == ^session)
      |> Ash.Query.select([:cost_usd, :turns])
      |> Ash.read!(authorize?: false)

    legacy = legacy(stage, session)

    %{
      cost_usd: Enum.reduce(rows, legacy.cost_usd, &add_decimal(&2, &1.cost_usd)),
      turns: Enum.reduce(rows, legacy.turns, &add_int(&2, &1.turns))
    }
  end

  defp legacy(stage, session) do
    Stage
    |> Ash.Query.for_read(:for_run, %{run_id: stage.run_id}, authorize?: false)
    |> Ash.Query.select([:id, :account_sessions])
    |> Ash.read!(authorize?: false)
    |> Enum.map(fn row -> Map.get(row.account_sessions || %{}, session, %{}) end)
    |> Enum.reduce(%{cost_usd: nil, turns: nil}, fn figures, acc ->
      %{
        cost_usd: max_decimal(acc.cost_usd, decimal(figures["cost_usd"])),
        turns: max_int(acc.turns, figures["turns"])
      }
    end)
  end

  defp turns(nil, _earlier, messages), do: messages
  defp turns(reported, earlier, nil), do: max(reported - (earlier || 0), 0)

  defp turns(reported, earlier, messages),
    do: min(max(reported - (earlier || 0), 0), messages)

  defp delta(nil, _earlier), do: nil
  defp delta(reported, nil), do: reported

  defp delta(reported, earlier) do
    d = Decimal.sub(reported, earlier)
    if Decimal.negative?(d), do: reported, else: d
  end

  defp tools_total(tools),
    do: tools |> Map.values() |> Enum.filter(&is_integer/1) |> Enum.sum()

  defp get(map, key), do: Map.get(map, key, Map.get(map, to_string(key)))

  defp decimal(nil), do: nil
  defp decimal(%Decimal{} = d), do: d
  defp decimal(n) when is_integer(n), do: Decimal.new(n)
  defp decimal(n) when is_float(n), do: Decimal.from_float(n)
  defp decimal(n) when is_binary(n), do: Decimal.new(n)

  defp add_decimal(nil, b), do: b
  defp add_decimal(a, nil), do: a
  defp add_decimal(a, b), do: Decimal.add(a, b)

  defp add_int(nil, b), do: b
  defp add_int(a, nil), do: a
  defp add_int(a, b), do: a + b

  defp max_decimal(nil, b), do: b
  defp max_decimal(a, nil), do: a
  defp max_decimal(a, b), do: Decimal.max(a, b)

  defp max_int(nil, b), do: b
  defp max_int(a, nil), do: a
  defp max_int(a, b), do: max(a, b)
end
