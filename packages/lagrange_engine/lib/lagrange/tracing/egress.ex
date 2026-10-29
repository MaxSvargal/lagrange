defmodule Lagrange.Tracing.Egress do
  @moduledoc """
  The one door a span leaves this node through.

  An `otel_exporter_traces` that wraps the real one -- configured as
  `{Lagrange.Tracing.Egress, {inner_module, inner_opts}}` -- and hands it only
  what `scrub/1` returns. A span is rebuilt with:

    * only the attributes named in `allowed_attributes/0`, everything else
      dropped by name, each `lagrange.` one also under its `axonn.` name for
      the pin that renames them (`observability/FR-011`);
    * only the events named in `allowed_events/0` (this platform's own wall
      event), each with only allowed attributes. Every other event is
      dropped: the packages record exceptions as events, and an exception's
      message and stacktrace are whatever the failing code put in them;
    * its status code kept and its message emptied, for the same reason.

  An allow-list, not a deny-list: the instrumentation packages add attributes
  of their own choosing, including `db.url` (`DATABASE_URL`, password
  included), `ash.tenant` (when `tenant:` is a string), and a failed query's
  message as status (a unique violation's `DETAIL` line holds the row's
  value). A new attribute stays invisible until someone decides it is safe.

  Links are kept: only `OpentelemetryOban` adds any, with ids and no
  attributes.
  """

  @behaviour :otel_exporter_traces

  require Logger
  require Record

  @last_export {__MODULE__, :last_export}
  @failing {__MODULE__, :failing}

  Record.defrecordp(:span, Record.extract(:span, from_lib: "opentelemetry/include/otel_span.hrl"))

  Record.defrecordp(
    :event,
    Record.extract(:event, from_lib: "opentelemetry/include/otel_span.hrl")
  )

  Record.defrecordp(
    :status,
    Record.extract(:status, from_lib: "opentelemetry_api/include/opentelemetry.hrl")
  )

  @allowed MapSet.new([
             # `OpentelemetryAsh`. `actor` and `tenant` are not here: the
             # package skips them when they are structs and exports them when
             # they are not.
             "type",
             "ash.action",
             "ash.resource",
             "ash.resource_short_name",
             "ash.authorize?",
             # `OpentelemetryEcto`, minus `db.url` and `db.statement`.
             "db.system",
             "db.type",
             "db.name",
             "db.instance",
             "source",
             "total_time_microseconds",
             "query_time_microseconds",
             "queue_time_microseconds",
             "decode_time_microseconds",
             "idle_time_microseconds",
             # `OpentelemetryOban`. No `args`.
             "messaging.system",
             "messaging.operation.name",
             "messaging.operation.type",
             "messaging.message.id",
             "messaging.client.id",
             "messaging.destination.name",
             "oban.job.job_id",
             "oban.job.worker",
             "oban.job.priority",
             "oban.job.attempt",
             "oban.job.max_attempts",
             "oban.job.inserted_at",
             "oban.job.scheduled_at",
             "error.type",
             # This platform's own, from `Lagrange.ModelAccess.Consumption.record_delegated/3` and the model
             # dispatch. Never `tenant_ref`, a prompt or a result.
             "lagrange.source_event_id",
             "lagrange.model_ref",
             "lagrange.backend_kind",
             "lagrange.funding_source",
             "lagrange.outcome",
             "lagrange.phase",
             "lagrange.harness.duration_ms",
             "lagrange.harness.duration_api_ms",
             # The OpenTelemetry GenAI conventions, from `Lagrange.Engine.Manifest.record/2`
             # and `Lagrange.Engine.Account.record/2`: names, models and counts.
             "gen_ai.operation.name",
             "gen_ai.agent.name",
             "gen_ai.request.model",
             "gen_ai.response.model",
             "gen_ai.usage.input_tokens",
             "gen_ai.usage.output_tokens",
             "lagrange.manifest_digest",
             "lagrange.prompt_version",
             # The wall event's (`Lagrange.Engine.Walls.record/1`): a code and a kind.
             "lagrange.wall.code",
             "lagrange.wall.kind",
             # A run's root, its stage jobs and its step spans
             # (`observability/FR-004`). Never the tenant id.
             "lagrange.run_id",
             "lagrange.flow",
             "lagrange.step",
             "lagrange.action",
             "lagrange.effect",
             "lagrange.tool",
             "lagrange.port",
             "lagrange.attempt",
             "lagrange.actor_kind",
             "lagrange.item",
             # `Lagrange.Tracing.Sampler`'s weight on a head-sampled trace.
             "SampleRate"
           ])

  # The events a span may carry out: this platform's own, by name. Any other
  # event (an exception's message and stacktrace) is dropped.
  @allowed_events MapSet.new(["lagrange.wall"])

  @doc "The event names a span may carry out of this node."
  @spec allowed_events() :: MapSet.t(String.t())
  def allowed_events, do: @allowed_events

  @doc "The attribute names a span may carry out of this node."
  @spec allowed_attributes() :: MapSet.t(String.t())
  def allowed_attributes, do: @allowed

  @impl true
  def init({module, opts}) when is_atom(module) do
    case :otel_exporter.init({module, opts}) do
      :undefined -> :ignore
      inner -> {:ok, inner}
    end
  end

  @impl true
  def export(spans, resource, {module, state}) do
    scrubbed =
      :ets.new(__MODULE__, [:ets.info(spans, :type), keypos: :ets.info(spans, :keypos)])

    result =
      try do
        :ets.foldl(fn span, acc -> :ets.insert(scrubbed, scrub(span)) && acc end, :ok, spans)
        module.export(scrubbed, resource, state)
      catch
        _kind, _reason -> :error
      after
        :ets.delete(scrubbed)
      end

    record(result)
  end

  @doc "When an export last succeeded on this node, or `nil`."
  @spec last_export() :: DateTime.t() | nil
  def last_export do
    :persistent_term.get(@last_export, nil)
  end

  defp record(:ok) do
    :persistent_term.put(@last_export, Lagrange.Engine.now())
    :persistent_term.put(@failing, false)
    :ok
  end

  defp record(failure) do
    unless :persistent_term.get(@failing, false) do
      :persistent_term.put(@failing, true)
      Logger.warning("trace export failed; spans are dropped until the collector answers")
    end

    failure
  end

  @impl true
  def shutdown(inner), do: :otel_exporter.shutdown(inner)

  @doc "A span as it may leave: allowed attributes and events only, no status message."
  @spec scrub(tuple()) :: tuple()
  def scrub(span(attributes: attributes, events: events, status: status) = record) do
    span(record,
      attributes: allow(attributes),
      events: no_events(events),
      status: no_message(status)
    )
  end

  defp allow({:attributes, count, length, _dropped, map}) do
    kept =
      map
      |> Map.filter(fn {key, _} -> MapSet.member?(@allowed, to_string(key)) end)
      |> with_old_names()

    :otel_attributes.new(kept, max(count, map_size(kept)), length)
  end

  defp allow(other), do: other

  defp with_old_names(map) do
    for {key, value} <- map, "lagrange." <> name <- [to_string(key)], into: map do
      {"axonn." <> name, value}
    end
  end

  # Only this platform's own events, each with only its allowed attributes.
  # The `events` record is rebuilt as a tuple, as `:otel_events` keeps it.
  defp no_events({:events, count, per_event, length, _dropped, list}) do
    kept =
      for event(name: name, attributes: attributes) = record <- list,
          MapSet.member?(@allowed_events, to_string(name)),
          do: event(record, attributes: allow(attributes))

    {:events, count, per_event, length, 0, kept}
  end

  defp no_events(other), do: other

  defp no_message(status() = record), do: status(record, message: "")
  defp no_message(other), do: other
end
