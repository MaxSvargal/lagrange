defmodule Lagrange.Observability.RollupReporter do
  @moduledoc """
  The `Telemetry.Metrics` reporter that aggregates every metric per minute
  in ETS and writes each finished minute as `Lagrange.Observability.Rollup`
  rows (`observability/FR-005`). Funnel rows are counted into
  `<namespace>.funnel.*.count` at the same flush.
  """
  @moduledoc tier: :internal
  use GenServer

  require Logger

  import Ecto.Query, only: [from: 2]

  alias Lagrange.Observability.Metrics
  alias Lagrange.Observability.Rollup
  alias Telemetry.Metrics.Counter
  alias Telemetry.Metrics.Distribution
  alias Telemetry.Metrics.LastValue
  alias Telemetry.Metrics.Sum

  @micro 1_000_000
  @funnel_node "*"
  @entry {{{:_, :"$1", :_}, :_}, :_}

  @type option ::
          {:name, atom()}
          | {:metrics, [Telemetry.Metrics.t()]}
          | {:flush_ms, pos_integer() | nil}
          | {:funnels?, boolean()}

  @doc "Starts a reporter; `name:` also names its table."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc """
  Writes every aggregate of a minute before `before` (default: the minute
  before the current one) and forgets it. Answers the rows written.
  """
  @spec flush(atom(), keyword()) :: non_neg_integer()
  def flush(name \\ __MODULE__, opts \\ []) do
    before = Keyword.get_lazy(opts, :before, fn -> minute(System.system_time(:second)) - 60 end)
    %{specs: specs, funnels?: funnels?} = :persistent_term.get({__MODULE__, name})

    rows = name |> entries_before(before) |> rows(specs)
    rows = if funnels?, do: rows ++ funnel_rows(name, before), else: rows
    write(rows)
    delete_before(name, before)
    if funnels?, do: :ets.insert(name, {:funnels_since, before})
    length(rows)
  end

  @impl GenServer
  def init(opts) do
    name = Keyword.fetch!(opts, :name)
    metrics = Keyword.get_lazy(opts, :metrics, &Lagrange.Observability.metrics/0)

    :ets.new(name, [:named_table, :public, :set, write_concurrency: true])

    specs = Map.new(metrics, &{name_of(&1), spec(&1)})

    :persistent_term.put({__MODULE__, name}, %{
      specs: specs,
      funnels?: Keyword.get(opts, :funnels?, false)
    })

    handlers =
      metrics
      |> Enum.group_by(& &1.event_name)
      |> Enum.map(fn {event, metrics} ->
        id = {__MODULE__, name, event}
        :ok = :telemetry.attach(id, event, &__MODULE__.handle_event/4, {name, metrics})
        id
      end)

    flush_ms = Keyword.get(opts, :flush_ms)
    if flush_ms, do: Process.send_after(self(), :flush, flush_ms)
    Process.flag(:trap_exit, true)
    {:ok, %{name: name, handlers: handlers, flush_ms: flush_ms}}
  end

  @impl GenServer
  def handle_info(:flush, state) do
    try do
      flush(state.name)
    rescue
      error -> Logger.warning("rollup flush failed: #{Exception.message(error)}")
    end

    Process.send_after(self(), :flush, state.flush_ms)
    {:noreply, state}
  end

  @impl GenServer
  def terminate(_reason, state) do
    Enum.each(state.handlers, &:telemetry.detach/1)
    :persistent_term.erase({__MODULE__, state.name})
    :ok
  end

  @doc false
  def handle_event(event, measurements, metadata, {table, metrics}) do
    minute = minute(System.system_time(:second))
    Enum.each(metrics, &record(table, &1, minute, measurements, metadata))
  rescue
    _error ->
      if event != [:lagrange, :observability, :reporter],
        do: :telemetry.execute([:lagrange, :observability, :reporter], %{count: 1}, %{})
  end

  defp record(table, metric, minute, measurements, metadata) do
    if keep?(metric, metadata) do
      key = {name_of(metric), minute, tags(metric, metadata)}
      aggregate(table, metric, key, value(metric, measurements, metadata))
    end
  end

  defp aggregate(table, %Counter{}, key, _value), do: bump(table, key, :count, 1)

  defp aggregate(_table, _metric, _key, nil), do: :ok

  defp aggregate(table, %Sum{}, key, value) do
    bump(table, key, :count, 1)
    bump(table, key, :sum, round(value * @micro))
  end

  defp aggregate(table, %LastValue{}, key, value) do
    bump(table, key, :count, 1)
    :ets.insert(table, {{key, :last}, value})
  end

  defp aggregate(table, %Distribution{} = metric, key, value) do
    bounds = bounds(metric)
    index = Enum.find_index(bounds, &(value <= &1)) || length(bounds)
    bump(table, key, :count, 1)
    bump(table, key, :sum, round(value * @micro))
    bump(table, key, {:bucket, index}, 1)
  end

  defp bump(table, key, field, by),
    do: :ets.update_counter(table, {key, field}, {2, by}, {{key, field}, 0})

  defp keep?(%{keep: nil}, _metadata), do: true
  defp keep?(%{keep: keep}, metadata), do: keep.(metadata) == true

  defp value(%{measurement: measurement}, measurements, _metadata) when is_atom(measurement),
    do: number(Map.get(measurements, measurement))

  defp value(%{measurement: fun}, measurements, _metadata) when is_function(fun, 1),
    do: number(fun.(measurements))

  defp value(%{measurement: fun}, measurements, metadata) when is_function(fun, 2),
    do: number(fun.(measurements, metadata))

  defp number(value) when is_number(value), do: value
  defp number(_value), do: nil

  defp tags(%{tags: []}, _metadata), do: []

  defp tags(%{tags: tags, tag_values: tag_values}, metadata) do
    values = tag_values.(metadata)
    Enum.map(tags, &{Atom.to_string(&1), to_string(Map.get(values, &1, ""))})
  end

  defp bounds(%Distribution{reporter_options: options}),
    do: Keyword.get(options, :buckets, Metrics.buckets())

  defp name_of(metric), do: Enum.join(metric.name, ".")

  defp spec(%Counter{}), do: %{kind: :counter, bounds: []}
  defp spec(%Sum{}), do: %{kind: :sum, bounds: []}
  defp spec(%LastValue{}), do: %{kind: :last_value, bounds: []}
  defp spec(%Distribution{} = metric), do: %{kind: :distribution, bounds: bounds(metric)}
  defp spec(_metric), do: %{kind: :counter, bounds: []}

  defp minute(seconds), do: seconds - rem(seconds, 60)

  defp entries_before(table, before) do
    table
    |> :ets.select([{@entry, [{:<, :"$1", before}], [:"$_"]}])
  end

  defp delete_before(table, before),
    do: :ets.select_delete(table, [{@entry, [{:<, :"$1", before}], [true]}])

  defp rows(entries, specs) do
    entries
    |> Enum.group_by(fn {{key, _field}, _value} -> key end, fn {{_key, field}, value} ->
      {field, value}
    end)
    |> Enum.flat_map(fn {{metric, minute, tags}, fields} ->
      case Map.fetch(specs, metric) do
        {:ok, spec} -> [row(metric, minute, tags, spec, Map.new(fields))]
        :error -> []
      end
    end)
  end

  defp row(metric, minute, tags, spec, fields) do
    %{
      metric: metric,
      minute: DateTime.from_unix!(minute),
      node: Atom.to_string(node()),
      tags: Map.new(tags),
      tags_key: Enum.map_join(tags, ",", fn {key, value} -> "#{key}=#{value}" end),
      kind: spec.kind,
      count: Map.get(fields, :count, 0),
      value: row_value(spec.kind, fields),
      bounds: spec.bounds,
      buckets:
        if(spec.kind == :distribution,
          do: for(i <- 0..length(spec.bounds), do: Map.get(fields, {:bucket, i}, 0)),
          else: []
        )
    }
  end

  defp row_value(:counter, fields), do: Map.get(fields, :count, 0) / 1
  defp row_value(:last_value, fields), do: fields |> Map.get(:last) |> then(&(&1 && &1 / 1))
  defp row_value(_kind, fields), do: Map.get(fields, :sum, 0) / @micro

  defp funnel_rows(name, before) do
    since =
      case :ets.lookup(name, :funnels_since) do
        [{:funnels_since, since}] -> since
        [] -> before - 60
      end

    if since >= before do
      []
    else
      since
      |> funnel_counts(before)
      |> Enum.map(fn {funnel, step, minute, count} ->
        %{
          metric: "#{Lagrange.Observability.Names.namespace()}.funnel.#{funnel}.#{step}.count",
          minute: DateTime.from_unix!(minute),
          node: @funnel_node,
          tags: %{},
          tags_key: "",
          kind: :counter,
          count: count,
          value: count / 1,
          bounds: [],
          buckets: []
        }
      end)
    end
  end

  defp funnel_counts(since, before) do
    from = DateTime.from_unix!(since)
    to = DateTime.from_unix!(before)

    from(event in "observability_funnel_events",
      where:
        event.inserted_at >= type(^from, :utc_datetime_usec) and
          event.inserted_at < type(^to, :utc_datetime_usec),
      group_by: [
        event.funnel,
        event.step,
        fragment("extract(epoch FROM ?)::bigint / 60", event.inserted_at)
      ],
      select:
        {event.funnel, event.step,
         fragment("(extract(epoch FROM ?)::bigint / 60) * 60", event.inserted_at),
         count(event.id)}
    )
    |> Lagrange.Resource.repo().all()
  end

  defp write([]), do: :ok

  defp write(rows) do
    result =
      Ash.bulk_create(rows, Rollup, :record,
        authorize?: false,
        return_errors?: true,
        stop_on_error?: false
      )

    Enum.each(result.errors || [], fn error ->
      :telemetry.execute([:lagrange, :observability, :reporter], %{count: 1}, %{})
      Logger.warning("a rollup was not written: #{Exception.message(error)}")
    end)
  end
end
