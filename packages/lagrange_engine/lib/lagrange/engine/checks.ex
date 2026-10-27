defmodule Lagrange.Engine.Checks do
  @moduledoc """
  Judges, records and routes a pipeline's declared checks
  (`agents/FR-409`-`FR-413`).

  ## The declared checks

  A stage names checks in `preconditions` (judged before it begins) and
  `after` (judged once it finished). `judge/4` answers one verdict per
  declared check, `route/5` says where the run goes next, and `event/2`
  builds the `:check_judged` event each verdict is recorded as. The engine
  reads no check by its product's name: a failure is a repair, a hold, an end
  or a continuation by what the declaration says.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Check.Context
  alias Lagrange.Engine.Check.Verdict
  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Run

  @placements [:preconditions, :after]

  @typedoc "A `{role, pass}` step of the pipeline."
  @type step :: {atom(), atom() | nil}

  @type routed ::
          {:go_on, map()}
          | {:repair, step(), map()}
          | {:hold, atom()}
          | {:end, atom()}

  @doc """
  Judges the checks `step` declares at `placement` (`:preconditions` or
  `:after`), in declared order, each against what the run holds.

  The engine answers every declared check with a verdict (`agents/FR-410`):
  one that raises, or answers outside the three verdicts, was not run
  (`agents/FR-413`), and the checks after a blocking failure were not run
  because of it.
  """
  @spec judge(module(), step(), :preconditions | :after, Context.t()) :: [Verdict.t()]
  def judge(module, step, placement, %Context{} = context) when placement in @placements do
    checks = Map.new(Info.checks(module), &{&1.name, &1})

    {verdicts, _blocked?} =
      module
      |> names(step, placement)
      |> Enum.flat_map(&List.wrap(checks[&1]))
      |> Enum.map_reduce(false, fn
        check, true ->
          {skipped(check), true}

        check, false ->
          verdict = run_check(check, context)
          emit_verdict(check, verdict, context)
          {verdict, verdict.verdict == :failed and check.blocking}
      end)

    verdicts
  end

  defp emit_verdict(_check, _verdict, %Context{run: nil}), do: :ok

  defp emit_verdict(check, verdict, %Context{run: run}) do
    flow = Map.get(run, :pipeline)

    Lagrange.Resource.Span.emit(
      [:lagrange, :flow, flow, :check, check.name, :verdict],
      %{count: 1},
      Lagrange.Resource.Span.metadata(%{
        flow: flow,
        check: check.name,
        verdict: verdict.verdict,
        run_id: run.id,
        tenant_id: run.tenant_id
      })
    )
  end

  @doc """
  Where the run goes given `verdicts` (`agents/FR-411`), in this order:

    1. a failed check that declares `refuses_on` ends the run with its cause;
    2. a failed blocking precondition holds the stage at its `hold_at` gate;
    3. a failed blocking `after` check repairs, at the step its `send_back`
       names (called as `(run, stage)` from `opts`) or at the stage itself;
    4. anything else goes on, a check not run included.

  `carried` is each check's contribution to the next input, under its name.
  """
  @spec route(module(), step(), :preconditions | :after, [Verdict.t()], keyword()) :: routed()
  def route(module, step, placement, verdicts, opts \\ []) when placement in @placements do
    checks = Map.new(Info.checks(module), &{&1.name, &1})

    failed =
      for %Verdict{verdict: :failed} = verdict <- verdicts,
          check = checks[verdict.check],
          do: check

    carried = carried(checks, verdicts)

    case {refusal(failed), placement, Enum.filter(failed, & &1.blocking)} do
      {cause, _placement, _blocking} when not is_nil(cause) ->
        {:end, cause}

      {nil, :preconditions, blocking} ->
        case Enum.find(blocking, & &1.hold_at) do
          %{hold_at: gate} -> {:hold, gate}
          nil -> {:go_on, carried}
        end

      {nil, :after, [check | _rest]} ->
        {:repair, send_back(check, step, opts), carried}

      {nil, :after, []} ->
        {:go_on, carried}
    end
  end

  @doc "The `:check_judged` event a verdict is recorded as, for the stage `stage_id`."
  @spec event(Verdict.t(), term()) :: {:check_judged, map()}
  def event(%Verdict{} = verdict, stage_id) do
    {:check_judged,
     %{
       stage_id: stage_id,
       check: verdict.check,
       verdict: verdict.verdict,
       blocking: verdict.blocking,
       artifact_id: verdict.artifact_id,
       duration_ms: verdict.duration_ms,
       report: jsonable(verdict.report),
       reason: jsonable(verdict.reason)
     }}
  end

  @doc "The events a check records beside its verdict, as `[{kind, payload}]`."
  @spec recorded(module(), Verdict.t()) :: [{atom(), map()}]
  def recorded(module, %Verdict{} = verdict) do
    case implementation(module, verdict.check) do
      nil -> []
      impl -> optional(impl, :recorded, [Verdict.to_tuple(verdict)], [])
    end
  end

  @doc "What the run records when the verification bound is spent on `verdicts`."
  @spec failures(module(), [Verdict.t()]) :: [term()]
  def failures(module, verdicts) do
    for %Verdict{verdict: :failed} = verdict <- verdicts,
        impl = implementation(module, verdict.check),
        failure <- optional(impl, :failures, [Verdict.to_tuple(verdict)], [verdict.report]),
        do: failure
  end

  @doc """
  Judges, records and routes `step`'s preconditions for `run`, before its stage
  row exists. A hold names the gate; an end carries the failed report.
  """
  @spec before(Run.t(), step(), term()) ::
          {:go_on, map()} | {:hold, atom()} | {:end, atom(), term()}
  def before(%Run{} = run, step, scope) do
    module = Pipelines.for_run(run)

    case names(module, step, :preconditions) do
      [] ->
        {:go_on, %{}}

      _declared ->
        context = %Context{
          run: run,
          step: step,
          scope: scope,
          artifacts: artifacts(module, step, :preconditions, run, nil)
        }

        verdicts = judge(module, step, :preconditions, context)
        Enum.each(verdicts, &record(run, nil, module, &1, scope))

        case route(module, step, :preconditions, verdicts, run: run) do
          {:end, cause} -> {:end, cause, refusal_detail(verdicts)}
          other -> other
        end
    end
  end

  @doc """
  The verdict of the declared check `name` on `run`, against the run's newest
  artifact of the type it judges; `nil` when the run's pipeline declares no
  such check.
  """
  @spec judge_named(Run.t(), atom(), term()) :: Verdict.t() | nil
  def judge_named(%Run{} = run, name, scope) do
    module = Pipelines.for_run(run)

    case Enum.find(Info.checks(module), &(&1.name == name)) do
      nil ->
        nil

      check ->
        artifacts =
          with type when type != :run <- check.judges,
               {:ok, %{} = artifact} <- latest_artifact(run.id, type) do
            %{type => artifact}
          else
            _none -> %{}
          end

        run_check(check, %Context{run: run, scope: scope, artifacts: artifacts})
    end
  end

  @doc """
  The artifacts the checks `step` declares at `placement` judge, by type: the
  newest recorded one of each, and for `:after` only one the stage `stage_id`
  produced. A type never recorded is left out, and its check judges `nil`.
  """
  @spec artifacts(module(), step(), :preconditions | :after, Run.t(), term()) :: %{
          atom() => term()
        }
  def artifacts(module, step, placement, %Run{id: run_id}, stage_id)
      when placement in @placements do
    checks = Map.new(Info.checks(module), &{&1.name, &1})

    for name <- names(module, step, placement),
        %{judges: type} <- List.wrap(checks[name]),
        type != :run,
        {:ok, %{} = artifact} <- [latest_artifact(run_id, type)],
        is_nil(stage_id) or artifact.stage_id == stage_id,
        into: %{},
        do: {type, artifact}
  end

  defp latest_artifact(run_id, type) do
    Engine.latest_artifact(run_id, type, authorize?: false)
  rescue
    error -> {:error, error}
  end

  @doc "Writes a verdict and the events its check records beside it, each its own row."
  @spec record(Run.t(), term(), module(), Verdict.t(), term()) :: :ok
  def record(%Run{} = run, stage_id, module, %Verdict{} = verdict, scope) do
    for {kind, payload} <- [event(verdict, stage_id) | recorded(module, verdict)] do
      case Engine.emit_run_event(
             %{run_id: run.id, kind: kind, stage_id: stage_id, payload: payload},
             scope: scope
           ) do
        {:ok, _event} ->
          :ok

        {:error, reason} ->
          Logger.warning("agents: run #{run.id} could not emit #{kind}: #{inspect(reason)}")
      end
    end

    :ok
  end

  defp refusal_detail(verdicts) do
    case Enum.find(verdicts, &(&1.verdict == :failed)) do
      nil -> %{}
      verdict -> verdict.report
    end
  end

  defp names(module, step, placement) do
    rows = Info.stages(module)
    {role, pass} = step

    row =
      Enum.find(rows, &(&1.role == role and &1.pass == pass)) ||
        if is_nil(pass), do: Enum.find(rows, &(&1.role == role))

    case row do
      nil -> []
      %{preconditions: names} when placement == :preconditions -> names
      %{after: names} when placement == :after -> names
      _row -> []
    end
  end

  defp implementation(module, name) do
    Enum.find_value(Info.checks(module), &(&1.name == name && &1.implementation))
  end

  defp run_check(check, %Context{} = context) do
    artifact = Map.get(context.artifacts, check.judges)
    started = Lagrange.Engine.Clock.monotonic_time(:millisecond)

    answer =
      try do
        check.implementation.judge(artifact, context)
      rescue
        error -> {:not_run, {:raised, Exception.message(error)}}
      catch
        kind, reason -> {:not_run, {kind, reason}}
      end

    verdict(check, artifact, answer, Lagrange.Engine.Clock.monotonic_time(:millisecond) - started)
  end

  defp verdict(check, artifact, answer, duration_ms) do
    base = %Verdict{
      check: check.name,
      blocking: check.blocking,
      artifact_id: artifact_id(artifact),
      duration_ms: duration_ms
    }

    case answer do
      {:passed, report} -> %{base | verdict: :passed, report: report}
      {:failed, report} -> %{base | verdict: :failed, report: report}
      {:not_run, reason} -> %{base | verdict: :not_run, reason: reason}
      other -> %{base | verdict: :not_run, reason: {:unexpected_answer, other}}
    end
  end

  defp skipped(check) do
    %Verdict{
      check: check.name,
      verdict: :not_run,
      blocking: check.blocking,
      reason: :after_blocking_failure
    }
  end

  defp artifact_id(%{id: id}), do: id
  defp artifact_id(%{"id" => id}), do: id
  defp artifact_id(_artifact), do: nil

  defp refusal(failed) do
    Enum.find_value(failed, fn
      %{refuses_on: {_harm, cause}} -> cause
      _check -> nil
    end)
  end

  defp send_back(%{send_back: {module, function}}, step, opts),
    do: apply(module, function, [opts[:run], opts[:stage]]) || step

  defp send_back(_check, step, _opts), do: step

  defp carried(checks, verdicts) do
    for verdict <- verdicts,
        check = checks[verdict.check],
        value = carried_value(check, verdict),
        value != %{},
        into: %{},
        do: {Atom.to_string(check.name), value}
  end

  defp carried_value(check, verdict) do
    {kind, report} = Verdict.to_tuple(verdict)

    optional(check.implementation, :carried, [{kind, report}], %{
      "verdict" => Atom.to_string(kind),
      "report" => jsonable(report)
    })
  end

  defp optional(module, function, args, default) do
    if Code.ensure_loaded?(module) and function_exported?(module, function, length(args)),
      do: apply(module, function, args),
      else: default
  end

  defp jsonable(term)
       when is_map(term) or is_list(term) or is_binary(term) or is_number(term) or
              is_boolean(term) or is_nil(term),
       do: term

  defp jsonable(term) when is_atom(term), do: Atom.to_string(term)
  defp jsonable(term), do: inspect(term, limit: 20, printable_limit: 400)
end
