defmodule Lagrange.Tracing.Sampler do
  @moduledoc """
  The `otel_sampler` that keeps a node's idle work out of the export
  (`observability/FR-010`). Configured as
  `config :opentelemetry, sampler: {Lagrange.Tracing.Sampler, opts}`.

    * A query span faster than `:slow_us` (default 10 ms) is dropped when it
      has no parent; with `ecto: :transaction`, also a fast `begin` or
      `commit` under one; with `ecto: :all`, every fast query. One that
      failed is kept.
    * A job root whose worker is on an Oban crontab firing more than once an
      hour is kept for one trace id in `:periodic_rate` (default 20) and
      carries `SampleRate`; its children carry it too.
    * Everything else is `parent_based(always_on)`.

  The periodic workers are read from each Oban instance's configuration as
  it starts (`periodic_workers/1`, called by `Lagrange.Tracing`).
  """
  @moduledoc tier: :public

  @behaviour :otel_sampler

  require Record

  Record.defrecordp(
    :span_ctx,
    Record.extract(:span_ctx, from_lib: "opentelemetry_api/include/opentelemetry.hrl")
  )

  @periodic {__MODULE__, :periodic}
  @tracestate "lagrange"
  @transaction ["begin", "commit"]

  @impl :otel_sampler
  def setup(opts) do
    opts = Map.new(opts)

    %{
      slow_us: Map.get(opts, :slow_us, 10_000),
      ecto: Map.get(opts, :ecto, :parentless),
      periodic_rate: Map.get(opts, :periodic_rate, 20),
      parent_based: :otel_sampler.new({:parent_based, %{root: :always_on}})
    }
  end

  @impl :otel_sampler
  def description(%{slow_us: slow_us, ecto: ecto, periodic_rate: rate}) do
    "Lagrange.Tracing.Sampler{slow_us:#{slow_us},ecto:#{ecto},periodic_rate:#{rate}}"
  end

  @impl :otel_sampler
  def should_sample(ctx, trace_id, links, name, kind, attributes, config) do
    parent = OpenTelemetry.Tracer.current_span_ctx(ctx)
    tracestate = tracestate(parent)

    cond do
      drop_query?(parent, attributes, config) ->
        {:drop, [], tracestate}

      periodic_root?(parent, attributes) ->
        rate = config.periodic_rate

        if rem(trace_id, rate) == 0,
          do: {:record_and_sample, [{"SampleRate", rate}], with_rate(tracestate, rate)},
          else: {:drop, [], tracestate}

      true ->
        {decision, extra, tracestate} =
          :otel_sampler.should_sample(
            config.parent_based,
            ctx,
            trace_id,
            links,
            name,
            kind,
            attributes
          )

        {decision, inherited_rate(tracestate) ++ extra, tracestate}
    end
  end

  @doc """
  Remembers the workers of `conf`'s crontab entries that fire more than once
  an hour, as `oban.job.worker` names them.
  """
  @spec periodic_workers(Oban.Config.t()) :: :ok
  def periodic_workers(%{plugins: plugins}) do
    workers =
      for {plugin, opts} <- plugins,
          plugin in [Oban.Cron, Oban.Plugins.Cron],
          entry <- Keyword.get(opts, :crontab, []),
          sub_hourly?(elem(entry, 0)),
          into: :persistent_term.get(@periodic, MapSet.new()),
          do: Oban.Worker.to_string(elem(entry, 1))

    :persistent_term.put(@periodic, workers)
  end

  defp sub_hourly?(expression) do
    case Oban.Cron.Expression.parse(expression) do
      {:ok, %{reboot?: false, minutes: minutes}} -> MapSet.size(minutes) > 1
      _ -> false
    end
  end

  defp drop_query?(parent, attributes, %{slow_us: slow_us, ecto: ecto}) do
    case attributes do
      %{total_time_microseconds: total} when total < slow_us ->
        not Map.has_key?(attributes, :"error.type") and
          (root?(parent) or ecto == :all or
             (ecto == :transaction and attributes[:"db.operation.name"] in @transaction))

      _ ->
        false
    end
  end

  defp periodic_root?(parent, attributes) do
    root?(parent) and
      MapSet.member?(
        :persistent_term.get(@periodic, MapSet.new()),
        to_string(attributes[:"oban.job.worker"])
      )
  end

  defp root?(span_ctx(is_valid: true)), do: false
  defp root?(_), do: true

  defp tracestate(span_ctx(tracestate: tracestate)), do: tracestate
  defp tracestate(_), do: :otel_tracestate.new()

  defp with_rate(tracestate, rate), do: :otel_tracestate.add(@tracestate, "sr#{rate}", tracestate)

  defp inherited_rate(tracestate) do
    case :otel_tracestate.get(@tracestate, tracestate) do
      "sr" <> rate -> [{"SampleRate", String.to_integer(rate)}]
      _ -> []
    end
  end
end
