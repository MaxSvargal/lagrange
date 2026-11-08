defmodule Lagrange.Engine.Executors.Tool do
  @moduledoc """
  A declared tool as a stage's executor (`agents/FR-415`, `agents/FR-416`,
  `agents/FR-417`): the stage's consumed artifacts in, its declared products
  out, no model, bounded by the tool's own timeout.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Engine.Executor

  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Executor
  alias Lagrange.Engine.Executor.Codec
  alias Lagrange.Engine.Executor.Request
  alias Lagrange.Engine.Manifest
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.TerminalCause
  alias Lagrange.Engine.Tool.Context, as: ToolContext
  alias Lagrange.Engine.StageProducts

  @type result :: {:ok, %{atom() => term()}} | {:failed, atom(), term()}

  @impl true
  def identity(pipeline, decl) do
    tool = tool!(pipeline, decl)

    %{
      executor: :tool,
      executor_id: tool.executor_id(),
      version: tool.version(),
      deterministic?: Lagrange.Engine.Tool.deterministic?(tool)
    }
  end

  @impl true
  def implementation(pipeline, %Pipeline.Stage{executor: {:tool, name}}) do
    case Info.tool(pipeline, name) do
      {:ok, %{implementation: tool}} -> {:ok, tool}
      :error -> {:error, {:tool_not_declared, name}}
    end
  end

  @impl true
  def bounds(pipeline, decl),
    do: %{silence_ms: :none, ceiling_ms: tool!(pipeline, decl).timeout()}

  @impl true
  def estimate(pipeline, decl, inputs) do
    tool = tool!(pipeline, decl)
    Code.ensure_loaded(tool)

    if function_exported?(tool, :estimate, 2),
      do: tool.estimate(inputs, struct!(ToolContext, run_id: nil)),
      else: :unknown
  end

  @impl true
  def run(%Context{stage: %{outcome: outcome} = stage} = context, _pipeline, _decl)
      when not is_nil(outcome),
      do: %{
        outcome: {:finished, outcome, StageProducts.get(stage, :output), context},
        harness: nil
      }

  def run(%Context{} = context, pipeline, decl) do
    consumed = consumed(context.run, decl)

    %{
      outcome: outcome(context, perform(context, tool!(pipeline, decl), decl.produces, consumed)),
      harness: nil
    }
  end

  @doc """
  Runs `tool` for the stage `context` names, records its invocation row and
  manifest entry, and answers what `produce/4` would.
  """
  @spec perform(Context.t(), module(), [atom()], map()) :: result()
  def perform(%Context{run: run, stage: stage} = context, tool, produces, consumed) do
    started_at = Lagrange.Engine.Clock.now()
    started = Lagrange.Engine.Clock.monotonic_time(:millisecond)

    tool_context = %ToolContext{
      run_id: run.id,
      stage_id: stage.id,
      tenant_id: run.tenant_id,
      scope: context.scope,
      deadline: started + tool.timeout()
    }

    request = context |> request(tool, consumed, tool_context)

    {raw, call} =
      Executor.dispatch(request, fn -> invoke(tool, consumed, tool_context) end, Codec.Term)

    result = products(raw, produces)
    duration_ms = Lagrange.Engine.Clock.monotonic_time(:millisecond) - started

    :ok = account(context, {request, call}, result, started_at, duration_ms)
    :ok = Manifest.record(context, Map.put(manifest_entry(tool), "call", "tool"))
    result
  end

  @doc """
  Runs the tool `step` of `pipeline` declares on `consumed`, through the
  dispatch, and keeps only the stage's declared products.
  """
  @spec produce(module(), Executor.step(), map(), ToolContext.t()) :: result()
  def produce(pipeline, step, consumed, %ToolContext{} = tool_context) do
    decl = Executor.declared(pipeline, step)
    tool = tool!(pipeline, decl)
    call(request(tool, consumed, tool_context), tool, decl.produces, consumed, tool_context)
  end

  @doc "The manifest entry naming the executor, the tool and its version (`agents/FR-417/S1`)."
  @spec manifest_entry(module()) :: map()
  def manifest_entry(tool) do
    %{"executor" => "tool", "tool" => to_string(tool.executor_id()), "version" => tool.version()}
  end

  @doc "A tool call's usage: one call, its duration and cost, no tokens or turns (`agents/FR-417/S2`)."
  @spec usage(%{duration_ms: non_neg_integer() | nil, cost_usd: Decimal.t() | number() | nil}) ::
          map()
  def usage(%{duration_ms: duration_ms} = figures) do
    %{
      duration_ms: duration_ms,
      tool_calls: 1,
      cost_usd: decimal(Map.get(figures, :cost_usd)),
      tokens: nil,
      turns: nil
    }
  end

  defp call(request, tool, produces, consumed, tool_context) do
    request
    |> Executor.dispatch(fn -> invoke(tool, consumed, tool_context) end)
    |> products(produces)
  end

  defp invoke(tool, consumed, tool_context) do
    tool.run(consumed, tool_context)
  rescue
    error ->
      {:failed, :tool_failed,
       %{error: Exception.message(error), exception: inspect(error.__struct__)}}
  catch
    kind, reason -> {:failed, :tool_failed, %{error: inspect({kind, reason})}}
  end

  defp products({:ok, produced}, produces) when is_map(produced) do
    kept = Map.take(produced, produces)

    case Enum.reject(produces, &Map.has_key?(kept, &1)) do
      [] -> {:ok, kept}
      missing -> {:failed, :product_missing, %{types: missing}}
    end
  end

  defp products({:failed, cause, detail}, _produces) do
    if cause in TerminalCause.values(),
      do: {:failed, cause, detail},
      else: {:failed, :tool_failed, %{cause: cause, detail: detail}}
  end

  defp products(other, _produces),
    do: {:failed, :tool_failed, %{unexpected: inspect(other, limit: 20)}}

  defp request(%Context{run: run} = context, tool, consumed, tool_context) do
    %{
      request(tool, consumed, tool_context)
      | tenant_id: run.tenant_id,
        mode: Map.get(run, :executor_mode) || :live,
        input_key: Executor.input_key(context),
        flow: Map.get(run, :pipeline)
    }
  end

  defp request(tool, consumed, tool_context) do
    %Request{
      executor_id: tool.executor_id(),
      version: tool.version(),
      operation: :run,
      inputs: inputs(consumed),
      run_scoped: Lagrange.Engine.Tool.run_scoped(tool),
      stage_id: tool_context.stage_id,
      run_id: tool_context.run_id
    }
  end

  defp inputs(consumed) do
    for {type, artifact} <- Enum.sort_by(consumed, &elem(&1, 0)) do
      {type, Map.get(artifact, :digest)}
    end
  end

  defp consumed(run, %Pipeline.Stage{consumes: consumes}) do
    for type <- consumes,
        {:ok, artifact} <- [Engine.latest_artifact(run.id, type, authorize?: false)],
        into: %{},
        do: {type, artifact}
  end

  defp outcome(context, {:ok, produced}),
    do: {:ok, context, Map.new(produced, fn {type, value} -> {to_string(type), value} end)}

  defp outcome(context, {:failed, cause, detail}),
    do: {:error, cause, jsonable(detail), context}

  defp account(context, {request, call}, result, started_at, duration_ms) do
    report = %{
      executor_id: request.executor_id,
      version: request.version,
      operation: request.operation,
      request_key: call.request_key,
      recording_id: call.recording_id,
      origin: call.origin,
      outcome: if(match?({:ok, _}, result), do: :ok, else: :failed),
      started_at: started_at,
      usage: usage(%{duration_ms: duration_ms, cost_usd: nil})
    }

    with {:ok, stage} <- Engine.get_stage(context.stage.id, scope: context.scope),
         {:ok, _stage} <- Engine.record_account(stage, report, scope: context.scope) do
      :ok
    else
      {:error, reason} ->
        Logger.warning(
          "agents: tool stage #{context.stage.id} could not record its account: #{inspect(reason)}"
        )

        :ok
    end
  end

  defp tool!(pipeline, %Pipeline.Stage{} = decl) do
    case implementation(pipeline, decl) do
      {:ok, tool} -> tool
      {:error, reason} -> raise ArgumentError, "#{inspect(pipeline)}: #{inspect(reason)}"
    end
  end

  defp decimal(nil), do: Decimal.new(0)
  defp decimal(%Decimal{} = value), do: value
  defp decimal(value) when is_integer(value), do: Decimal.new(value)
  defp decimal(value) when is_float(value), do: Decimal.from_float(value)

  defp jsonable(%{__struct__: _} = struct), do: inspect(struct)

  defp jsonable(map) when is_map(map),
    do: Map.new(map, fn {k, v} -> {to_string(k), jsonable(v)} end)

  defp jsonable(list) when is_list(list), do: Enum.map(list, &jsonable/1)
  defp jsonable(tuple) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> jsonable()
  defp jsonable(value), do: value
end
