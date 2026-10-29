defmodule Lagrange.Tracing do
  @moduledoc """
  Where tracing is turned on, and the only module that knows whether it is.

  One switch, `AXONN_TRACING`, read in `config/runtime.exs` into
  `config :lagrange_engine, Lagrange.Tracing, enabled: ...`. `setup/0` runs once at boot,
  before the supervision tree, and either attaches everything or nothing:

    * the Ash tracer, as **application env** rather than through
      `Ash.Scope.ToOpts.get_tracer/1` -- see below;
    * `OpentelemetryEcto` on the repo's `telemetry_prefix`, so a query nests
      under the action that ran it;
    * `OpentelemetryOban`'s job handler, with `span_relationship: :child`, so a
      stage's job continues the trace of the run that enqueued it.

  ⚠️ The tracer is global, not handed out by `Lagrange.Scope`: `get_tracer/1` sees
  only calls passing `scope:`, and every worker, sweep and system actor calls
  without one, so scope-based tracing would miss the background work.

  `Ash.Actions.Helpers` merges the env tracer into every call, scoped or not,
  and de-duplicates it against a scope's.

  ## Off is off

  With the switch off nothing is attached and every helper here is the
  untraced call it wraps -- `insert_job/1` is `Oban.insert/1`, `async_nolink/2`
  is `Task.Supervisor.async_nolink/2`. That is not an optimisation: a traced
  insert writes a `traceparent` into the job's `meta`, and a node without a
  collector must not grow a column nobody reads.

  ## What leaves the node

  Only what `Lagrange.Tracing.Egress` lets through. It wraps whatever exporter is
  configured, and its allow-list is the one place that decides which span
  attributes may leave -- the packages above add more than this platform
  wants exported (`db.url` is the repo's URL, password included).
  """

  use Boundary, check: [in: false, out: false]

  require OpenTelemetry.Tracer

  @oban_handlers ~w(job_start job_stop job_exception)
                 |> Enum.map(&"Elixir.OpentelemetryOban.JobHandler.#{&1}")
  @oban_init {Lagrange.Tracing.Sampler, :oban_init}
  @attached {__MODULE__, :attached}

  @doc "Whether the configuration asks for tracing on this node."
  @spec enabled?() :: boolean()
  def enabled? do
    :lagrange_engine
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:enabled, false)
  end

  @doc "When a span export last succeeded on this node, or `nil`."
  @spec last_export() :: DateTime.t() | nil
  defdelegate last_export, to: Lagrange.Tracing.Egress

  @doc "Whether tracing is attached right now. What every helper below asks."
  @spec active?() :: boolean()
  def active?, do: :persistent_term.get(@attached, false)

  @doc """
  Attaches tracing when the configuration asks for it; otherwise does nothing.

  Called once from `Lagrange.Platform.Application.boot!/0`.
  """
  @spec setup() :: :ok
  def setup do
    if enabled?(), do: attach(), else: :ok
  end

  @doc """
  Attaches the Ash tracer and the Ecto and Oban handlers.

  Idempotent. Public for the tests that turn tracing on for one module;
  production reaches it only through `setup/0`.
  """
  @spec attach() :: :ok
  def attach do
    detach()

    Application.put_env(:ash, :tracer, [
      OpentelemetryAsh | List.wrap(Lagrange.Config.get_env(:ash, :tracer))
    ])

    # ⚠️ `db_statement: :disabled` is the package default, restated because
    # the text of a query is the one Ecto attribute that can carry a tenant's
    # data and it must not start doing so on a dependency bump.
    :ok =
      :telemetry.attach(
        {OpentelemetryEcto, ecto_prefix() ++ [:query]},
        ecto_prefix() ++ [:query],
        &__MODULE__.handle_query/4,
        db_statement: :disabled
      )

    :ok = OpentelemetryOban.setup(job: [span_relationship: :child], plugin: :disabled)

    :ok =
      :telemetry.attach(
        @oban_init,
        [:oban, :supervisor, :init],
        &__MODULE__.handle_oban_init/4,
        nil
      )

    :persistent_term.put(@attached, true)
    :ok
  end

  @doc "Undoes `attach/0`. For tests."
  @spec detach() :: :ok
  def detach do
    case Lagrange.Config.get_env(:ash, :tracer) |> List.wrap() |> List.delete(OpentelemetryAsh) do
      [] -> Application.delete_env(:ash, :tracer)
      rest -> Application.put_env(:ash, :tracer, rest)
    end

    :telemetry.detach({OpentelemetryEcto, ecto_prefix() ++ [:query]})
    Enum.each(@oban_handlers, &:telemetry.detach/1)
    :telemetry.detach(@oban_init)
    :persistent_term.put(@attached, false)
    :ok
  end

  @doc """
  Runs `fun` inside a span named `name`, or just runs it when tracing is off.

  The span's length is the call's duration, which is how a model invocation
  gets one without its emitter having to measure it.
  """
  @spec with_span(String.t(), map(), (-> result)) :: result when result: var
  def with_span(name, attributes, fun) when is_function(fun, 0) do
    if active?() do
      OpenTelemetry.Tracer.with_span name, %{attributes: attributes} do
        fun.()
      end
    else
      fun.()
    end
  end

  @doc """
  Adds attributes to the current span. A no-op outside one, or when off.

  ⚠️ Never raises. `Lagrange.ModelAccess.Consumption.record_delegated/3` calls it on the way to enqueueing
  a ledger row, and a span attribute is not worth a consumption record.
  """
  @spec set_attributes(map()) :: :ok
  def set_attributes(attributes) do
    if active?(), do: OpenTelemetry.Tracer.set_attributes(attributes)
    :ok
  rescue
    _ -> :ok
  end

  @doc """
  Adds an event named `name` to the current span. A no-op outside one, or
  when off. Only the event names `Lagrange.Tracing.Egress` allows leave the
  node, with only their allowed attributes.

  ⚠️ Never raises, for `set_attributes/1`'s reason.
  """
  @spec add_event(String.t(), map()) :: :ok
  def add_event(name, attributes) do
    if active?(), do: OpenTelemetry.Tracer.add_event(name, attributes)
    :ok
  rescue
    _ -> :ok
  end

  @doc """
  `Oban.insert/1`, carrying the current trace into the job's `meta` when on.
  A job naming a `run_id` joins that run's trace: when the current span is
  in another trace, or there is none, the job's parent is the run's root
  and the span in hand becomes a link (`observability/FR-004`).
  """
  @spec insert_job(Oban.Job.changeset()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def insert_job(changeset) do
    if active?() do
      run_id = run_id(changeset)

      case run_id && foreign_run_root(run_id) do
        nil ->
          send_job(changeset, run_id, [])

        root ->
          links =
            case OpenTelemetry.Tracer.current_span_ctx() do
              :undefined -> []
              span_ctx -> [OpenTelemetry.link(span_ctx)]
            end

          token = OpenTelemetry.Ctx.attach(OpenTelemetry.Tracer.set_current_span(%{}, root))

          try do
            send_job(changeset, run_id, links)
          after
            OpenTelemetry.Ctx.detach(token)
          end
      end
    else
      Oban.insert(changeset)
    end
  end

  @doc """
  `OpentelemetryEcto`'s query handler, with the attributes
  `Lagrange.Tracing.Sampler` decides on: `error.type` on a failed query and
  `db.operation.name` on a `begin` or `commit`.
  """
  @spec handle_query([atom()], map(), map(), keyword()) :: :ok
  def handle_query(event, measurements, metadata, config) do
    extra =
      case metadata do
        %{result: {:error, %struct{}}} -> %{"error.type": inspect(struct)}
        %{result: {:error, _}} -> %{"error.type": "error"}
        %{query: query} when query in ["begin", "commit"] -> %{"db.operation.name": query}
        _ -> %{}
      end

    OpentelemetryEcto.handle_event(
      event,
      measurements,
      metadata,
      Keyword.put(config, :additional_attributes, extra)
    )
  end

  @doc "Hands a starting Oban instance's crontab to `Lagrange.Tracing.Sampler`."
  @spec handle_oban_init([atom()], map(), map(), term()) :: :ok
  def handle_oban_init(_event, _measurements, %{conf: conf}, _config) do
    Lagrange.Tracing.Sampler.periodic_workers(conf)
  end

  defp ecto_prefix, do: Lagrange.Resource.repo().config()[:telemetry_prefix]

  defp send_job(changeset, run_id, links) do
    queue = Ecto.Changeset.get_field(changeset, :queue)
    worker = Ecto.Changeset.get_field(changeset, :worker)

    attributes =
      %{
        "messaging.system": :oban,
        "messaging.operation.name": "send",
        "messaging.operation.type": :create,
        "messaging.client.id": worker,
        "messaging.destination.name": queue,
        "oban.job.worker": worker
      }
      |> then(&if(run_id, do: Map.put(&1, :"lagrange.run_id", run_id), else: &1))

    OpenTelemetry.Tracer.with_span "send #{queue}", %{
      attributes: attributes,
      kind: :producer,
      links: links
    } do
      meta =
        []
        |> :otel_propagator_text_map.inject()
        |> Enum.into(Ecto.Changeset.get_field(changeset, :meta) || %{})

      case Oban.insert(Ecto.Changeset.change(changeset, %{meta: meta})) do
        {:ok, job} ->
          OpenTelemetry.Tracer.set_attributes(%{
            "messaging.message.id": job.id,
            "oban.job.job_id": job.id,
            "oban.job.priority": job.priority,
            "oban.job.max_attempts": job.max_attempts
          })

          {:ok, job}

        other ->
          other
      end
    end
  end

  defp run_id(changeset) do
    with %{} = args <- Ecto.Changeset.get_field(changeset, :args),
         run_id when is_binary(run_id) <- args["run_id"] || args[:run_id],
         {:ok, run_id} <- Ecto.UUID.cast(run_id) do
      run_id
    else
      _ -> nil
    end
  end

  @doc """
  Opens and ends the root span `lagrange.flow.<flow>.run` of a just-admitted
  run, with no parent: its trace id is the run id (`Lagrange.Tracing.RunIds`).
  A span in hand becomes a link. A no-op when off.
  """
  @spec run_root(%{id: Ecto.UUID.t(), pipeline: atom()}) :: :ok
  def run_root(%{id: run_id, pipeline: flow}) do
    if active?() do
      links =
        case OpenTelemetry.Tracer.current_span_ctx() do
          :undefined -> []
          span_ctx -> [OpenTelemetry.link(span_ctx)]
        end

      Lagrange.Tracing.RunIds.with_root(run_id, fn ->
        span =
          OpenTelemetry.Tracer.start_span(%{}, "lagrange.flow.#{flow}.run", %{
            attributes: %{"lagrange.run_id": run_id, "lagrange.flow": to_string(flow)},
            links: links
          })

        OpenTelemetry.Span.end_span(span)
      end)
    end

    :ok
  rescue
    _ -> :ok
  end

  defp foreign_run_root(run_id) do
    {trace_id, span_id} = Lagrange.Tracing.RunIds.ids(run_id)

    case OpenTelemetry.Tracer.current_span_ctx() do
      :undefined ->
        :otel_tracer.from_remote_span(trace_id, span_id, 1)

      span_ctx ->
        if OpenTelemetry.Span.trace_id(span_ctx) == trace_id,
          do: nil,
          else: :otel_tracer.from_remote_span(trace_id, span_id, 1)
    end
  end

  @doc """
  `Task.Supervisor.async_nolink/2`, carrying the current trace into the task
  when on. Without it a task's spans are roots of traces of their own.
  """
  @spec async_nolink(Supervisor.supervisor(), (-> term())) :: Task.t()
  def async_nolink(supervisor, fun) do
    if active?() do
      OpentelemetryProcessPropagator.Task.Supervisor.async_nolink(supervisor, fun)
    else
      Task.Supervisor.async_nolink(supervisor, fun)
    end
  end

  @doc """
  `Task.Supervisor.start_child/2`, carrying the current trace into the child
  when on.
  """
  @spec start_child(Supervisor.supervisor(), (-> term())) :: DynamicSupervisor.on_start_child()
  def start_child(supervisor, fun) do
    if active?() do
      OpentelemetryProcessPropagator.Task.Supervisor.start_child(supervisor, fun)
    else
      Task.Supervisor.start_child(supervisor, fun)
    end
  end
end
