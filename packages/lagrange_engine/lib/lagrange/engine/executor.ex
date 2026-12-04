defmodule Lagrange.Engine.Executor do
  @moduledoc """
  What runs a stage's body (`engine/FR-414`, `agents/FR-416`, `agents/FR-418`):
  the model harness or a declared tool, resolved from the stage's `executor`
  option. The stage path asks this module and never the executor's kind.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Executor.Request
  alias Lagrange.Engine.Executors
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Roles.Context

  @type step :: {atom(), atom() | nil}
  @type identity :: %{
          executor: :model | :tool,
          executor_id: atom(),
          version: String.t(),
          deterministic?: boolean()
        }
  @type bounds :: %{silence_ms: pos_integer() | :none, ceiling_ms: pos_integer()}
  @type estimate ::
          {:ok, %{cost_usd: Decimal.t(), duration_ms: pos_integer(), basis: atom()}} | :unknown

  @callback identity(module(), Pipeline.Stage.t()) :: identity()
  @callback implementation(module(), Pipeline.Stage.t()) :: {:ok, module()} | {:error, term()}
  @callback run(Context.t(), module(), Pipeline.Stage.t()) :: %{
              outcome: term(),
              harness: map() | nil
            }
  @callback bounds(module(), Pipeline.Stage.t()) :: bounds()
  @callback estimate(module(), Pipeline.Stage.t(), map()) :: estimate()

  @type call :: %{
          request_key: String.t(),
          recording_id: Ash.UUID.t() | nil,
          origin: :live | :replayed
        }

  @event [:lagrange, :executor, :call]

  @doc "The executor, its id and version, and whether its products are reusable by key."
  @spec identity(module(), step()) :: identity()
  def identity(pipeline, step), do: delegate(pipeline, step, :identity, [])

  @doc "The module behind the stage's body: the role module, or the tool."
  @spec implementation(module(), step()) :: {:ok, module()} | {:error, term()}
  def implementation(pipeline, step) do
    decl = resolved(pipeline, step)
    executor(decl).implementation(pipeline, decl)
  end

  @doc "The stage's silence deadline (or `:none`) and ceiling."
  @spec bounds(module(), step()) :: bounds()
  def bounds(pipeline, step), do: delegate(pipeline, step, :bounds, [])

  @doc "What the stage's call is expected to cost, or `:unknown`."
  @spec estimate(module(), step(), map()) :: estimate()
  def estimate(pipeline, step, inputs), do: delegate(pipeline, step, :estimate, [inputs])

  @doc """
  Runs the stage's body in the calling process, answering its outcome and the
  harness account (`nil` for a tool).
  """
  @spec run(Context.t()) :: %{outcome: term(), harness: map() | nil}
  def run(%Context{run: run, stage: stage} = context) do
    pipeline = Pipelines.for_run(run)
    decl = resolved(pipeline, {stage.role, Map.get(stage, :pass)})
    flow = Map.get(run, :pipeline)

    Lagrange.Resource.Span.span(
      [:lagrange, :flow, flow, :step, stage.role],
      %{
        flow: flow,
        step: stage.role,
        run_id: run.id,
        stage_id: stage.id,
        tenant_id: run.tenant_id,
        attempt: Map.get(stage, :attempt)
      },
      fn ->
        Lagrange.Tracing.with_span(
          "lagrange.flow.#{flow}.step.#{stage.role}",
          %{
            "lagrange.run_id": run.id,
            "lagrange.flow": to_string(flow),
            "lagrange.step": to_string(stage.role)
          },
          fn -> executor(decl).run(context, pipeline, decl) end
        )
      end,
      &step_outcome/1
    )
  end

  defp step_outcome(%{outcome: {:failed, cause, _detail}}),
    do: {:error, Lagrange.Resource.Span.metadata(%{error_kind: cause})}

  defp step_outcome(_result), do: {:ok, %{}}

  @doc """
  The one door every executor call passes (`agents/FR-418`): emits
  `[:lagrange, :executor, :call]` with the call's identifiers and duration, inside
  the `[:lagrange, :model | :tool, flow, step]` span (`observability/FR-001`), and
  answers `fun.()` unchanged.
  """
  @spec dispatch(Request.t(), (-> result)) :: result when result: term()
  def dispatch(%Request{} = request, fun) when is_function(fun, 0) do
    started = Lagrange.Engine.Clock.monotonic_time()
    {prefix, meta} = family(request)

    try do
      Lagrange.Resource.Span.span(prefix, meta, fun)
    after
      Lagrange.Resource.Span.emit(
        @event,
        %{duration: Lagrange.Engine.Clock.monotonic_time() - started},
        Lagrange.Resource.Span.metadata(meta)
      )
    end
  end

  defp family(%Request{} = request) do
    meta = %{run_id: request.run_id, stage_id: request.stage_id, tenant_id: request.tenant_id}
    flow = request.flow || :unknown

    if request.executor_id == Executors.Model.executor_id(),
      do:
        {[:lagrange, :model, flow, request.step || :unknown],
         Map.merge(meta, %{flow: flow, step: request.step, model: request.executor_id})},
      else:
        {[:lagrange, :tool, flow, request.executor_id],
         Map.merge(meta, %{flow: flow, tool: request.executor_id})}
  end

  @doc """
  `dispatch/2` in the request's executor mode (`engine/FR-419`,
  `agents/FR-420`, `agents/FR-421`), answering the result and the call's
  identity for its invocation. `:live` calls `fun`; `:record` calls it and
  keeps the reply `codec` encodes, never failing the call over the store;
  `:replay` serves the recording through `replay:` (the codec's `decode/1`
  by default) and never calls `fun`, keyed under the version of the
  executor's recordings imported for the run, when it has any. A replay miss
  fails the run with `:recording_missing` and stops the stage quietly.
  """
  @spec dispatch(Request.t(), (-> result), module(), keyword()) :: {result, call()}
        when result: term()
  def dispatch(%Request{} = request, fun, codec, opts \\ []) when is_function(fun, 0) do
    request = recorded_version(%{request | ordinal: next_ordinal(request)})
    key = Request.key(request)
    serve = Keyword.get(opts, :replay, &codec.decode/1)

    call(request.mode, request, key, fun, {codec, serve})
  end

  defp recorded_version(%Request{mode: :replay, run_id: run_id} = request)
       when is_binary(run_id) do
    case Recording.imported_version(request.tenant_id, run_id, request.executor_id) do
      nil -> request
      version -> %{request | version: version}
    end
  end

  defp recorded_version(request), do: request

  defp call(:replay, request, key, _fun, {_codec, serve}) do
    case Recording.serve(request.tenant_id, key, request.run_id) do
      {:ok, recording} ->
        result = dispatch(request, fn -> serve.(recording.reply_lines) end)
        :ok = Recording.apply_effects(recording, request.workspace)
        {result, identity(key, recording.id, :replayed)}

      {:error, :not_found} ->
        missing(request, Recording.miss(request.tenant_id, key))
    end
  end

  defp call(:record, request, key, fun, {codec, _serve}) do
    before = Recording.snapshot(request.workspace)
    result = dispatch(request, fun)

    recording_id =
      with {:ok, lines} <- codec.encode(result),
           effects = %{
             workspace_patch:
               Recording.patch(request.workspace, before, Recording.snapshot(request.workspace)),
             artifact_keys: []
           },
           {:ok, recording} <- Recording.put(request, key, lines, effects) do
        recording.id
      else
        _unrecorded -> nil
      end

    {result, identity(key, recording_id, :live)}
  end

  defp call(_live, request, key, fun, _codec),
    do: {dispatch(request, fun), identity(key, nil, :live)}

  defp identity(key, recording_id, origin),
    do: %{request_key: key.digest, recording_id: recording_id, origin: origin}

  defp missing(request, detail) do
    with {:ok, run} <- Ash.get(Lagrange.Engine.Run, request.run_id, authorize?: false),
         stage =
           request.stage_id &&
             Ash.get!(Lagrange.Engine.Stage, request.stage_id, authorize?: false),
         {:ok, _failed} <-
           Lagrange.Engine.fail_run(
             run,
             :recording_missing,
             %{failed_stage: stage && stage.role, detail: detail},
             authorize?: false
           ) do
      :ok
    else
      failed ->
        Logger.warning(
          "agents: run #{request.run_id} replay miss not recorded: #{inspect(failed)}"
        )
    end

    exit({:shutdown, {:run_not_executable, request.run_id, :failed}})
  end

  @doc """
  The stage's key with its input left out: the context a call's request key
  builds on, so a changed instruction differs in `:request` alone.
  """
  @spec input_key(Context.t()) :: String.t() | nil
  def input_key(%Context{run: run, stage: %{id: id, role: role} = stage, profiles: profiles}) do
    slot = {__MODULE__, :input_key, id}

    case Process.get(slot) do
      nil ->
        key =
          case Lagrange.Engine.Reuse.stage_key(
                 run,
                 %{role: role, pass: Map.get(stage, :pass), input: %{}},
                 profiles
               ) do
            nil -> nil
            key -> Lagrange.Engine.Key.to_string(key)
          end

        Process.put(slot, key)
        key

      key ->
        key
    end
  end

  def input_key(_context), do: nil

  # ⚠️ Counted per stage process: a stage's calls are made in order by the
  # one process running it.
  defp next_ordinal(%Request{stage_id: stage_id, operation: operation}) do
    slot = {__MODULE__, :ordinal, stage_id, operation}
    ordinal = (Process.get(slot) || 0) + 1
    Process.put(slot, ordinal)
    ordinal
  end

  @doc """
  The stage row `step` names in `pipeline`, registered or not. A step the
  declaration does not name is run by the model harness, as before executors.
  """
  @spec declared(module(), step()) :: Pipeline.Stage.t() | nil
  def declared(pipeline, {role, pass} = step) do
    case Pipelines.fetch(pipeline) do
      {:ok, _module} ->
        Pipeline.stage_at(pipeline, step)

      :error ->
        stages = Info.stages(pipeline)

        Enum.find(stages, &(&1.role == role and &1.pass == pass)) ||
          (pass == nil && Enum.find(stages, &(&1.role == role)))
    end
  end

  defp resolved(pipeline, {role, pass} = step),
    do: declared(pipeline, step) || %Pipeline.Stage{role: role, pass: pass, next: :complete}

  defp delegate(pipeline, step, function, args) do
    decl = resolved(pipeline, step)
    apply(executor(decl), function, [pipeline, decl | args])
  end

  defp executor(%Pipeline.Stage{executor: {:tool, _name}}), do: Executors.Tool
  defp executor(%Pipeline.Stage{}), do: Executors.Model
end
