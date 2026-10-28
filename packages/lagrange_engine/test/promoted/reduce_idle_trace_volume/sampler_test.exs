defmodule Lagrange.Promoted.ReduceIdleTraceVolume.SamplerTest do
  @moduledoc """
  Promoted out of the archived change reduce-idle-trace-volume.

  `observability/FR-010` -- which spans `Lagrange.Tracing.Sampler` keeps, and
  that a head-sampled trace leaves the node carrying its weight.
  """

  # Sync: app_env -- the periodic workers and the span exporter are node-global
  use ExUnit.Case, async: false

  require Record

  Record.defrecordp(:span, Record.extract(:span, from_lib: "opentelemetry/include/otel_span.hrl"))

  Record.defrecordp(
    :tracer,
    Record.extract(:tracer, from_lib: "opentelemetry/src/otel_tracer.hrl")
  )

  Record.defrecordp(
    :span_ctx,
    Record.extract(:span_ctx, from_lib: "opentelemetry_api/include/opentelemetry.hrl")
  )

  alias Lagrange.Tracing.Sampler

  defmodule KeptIds do
    @moduledoc false
    def generate_trace_id, do: 20 * 7
    def generate_span_id, do: 7
  end

  defmodule Minutely do
    @moduledoc false
    use Oban.Worker

    @impl Oban.Worker
    def perform(_job), do: :ok
  end

  defmodule Quarterly do
    @moduledoc false
    use Oban.Worker

    @impl Oban.Worker
    def perform(_job), do: :ok
  end

  defmodule Daily do
    @moduledoc false
    use Oban.Worker

    @impl Oban.Worker
    def perform(_job), do: :ok
  end

  defmodule Repo do
    @moduledoc false
    def config, do: [database: "lagrange", hostname: "localhost"]
    def __adapter__, do: Ecto.Adapters.Postgres
  end

  @minutely inspect(__MODULE__.Minutely)
  @rate 20

  setup do
    previous = :persistent_term.get({Sampler, :periodic}, MapSet.new())
    on_exit(fn -> :persistent_term.put({Sampler, :periodic}, previous) end)
    :persistent_term.put({Sampler, :periodic}, MapSet.new())

    Sampler.periodic_workers(
      Oban.Config.new(
        repo: Repo,
        plugins: [
          {Oban.Plugins.Cron,
           crontab: [
             {"* * * * *", __MODULE__.Minutely},
             {"*/15 * * * *", __MODULE__.Quarterly},
             {"17 4 * * *", __MODULE__.Daily}
           ]}
        ]
      )
    )

    :ok
  end

  defp sampler(opts \\ %{}), do: :otel_sampler.new({Sampler, opts})

  defp decide(sampler, ctx, attributes, trace_id \\ @rate * 7) do
    :otel_sampler.should_sample(sampler, ctx, trace_id, [], "span", :internal, attributes)
  end

  defp root, do: :otel_ctx.new()

  defp under(sampled?, tracestate \\ :otel_tracestate.new()) do
    parent = :otel_tracer.from_remote_span(@rate * 3, 99, if(sampled?, do: 1, else: 0))

    :otel_tracer.set_current_span(
      :otel_ctx.new(),
      span_ctx(parent, tracestate: tracestate, is_remote: false)
    )
  end

  defp query(total_us, extra \\ %{}),
    do:
      Map.merge(%{"db.type": :sql, source: "oban_jobs", total_time_microseconds: total_us}, extra)

  defp job(worker), do: %{"messaging.system": :oban, "oban.job.worker": worker}

  describe "observability/FR-010/S1" do
    @describetag scenario: "observability/FR-010/S1"

    @tag subject: "observability/FR-010/S1"
    test "a fast query span with no parent is dropped" do
      assert {:drop, [], _} = decide(sampler(), root(), query(900))
    end

    @tag subject: "observability/FR-010/a-slow-or-failed-query-span-with-no"
    test "a slow, or failed, query span with no parent is kept" do
      assert {:record_and_sample, _, _} = decide(sampler(), root(), query(10_000))

      assert {:record_and_sample, _, _} =
               decide(sampler(), root(), query(900, %{"error.type": "Postgrex.Error"}))
    end

    @tag subject: "observability/FR-010/the-threshold-is-the-sampler-s-option"
    test "the threshold is the sampler's option" do
      assert {:record_and_sample, _, _} = decide(sampler(%{slow_us: 500}), root(), query(900))
    end

    @tag subject: "observability/FR-010/a-failed-query-carries-error-type-and-a"
    test "a failed query carries error.type, and a begin carries its operation" do
      :otel_simple_processor.set_exporter(:otel_exporter_pid, self())
      on_exit(fn -> :otel_simple_processor.set_exporter(:none) end)

      meta = %{source: nil, repo: Repo, type: :ecto_sql_query, params: []}

      Lagrange.Tracing.handle_query(
        [:t, :query],
        %{total_time: 1_000},
        Map.merge(meta, %{
          query: "SELECT 1",
          result: {:error, %Postgrex.Error{message: "a secret"}}
        }),
        db_statement: :disabled
      )

      assert_receive {:span, span(attributes: failed)}
      assert :otel_attributes.map(failed)[:"error.type"] == "Postgrex.Error"

      Lagrange.Tracing.handle_query(
        [:t, :query],
        %{total_time: 1_000},
        Map.merge(meta, %{
          query: "begin",
          result: {:ok, %{}}
        }),
        db_statement: :disabled
      )

      assert_receive {:span, span(attributes: begin)}
      assert :otel_attributes.map(begin)[:"db.operation.name"] == "begin"
    end
  end

  describe "observability/FR-010/S2" do
    @describetag scenario: "observability/FR-010/S2"

    @tag subject: "observability/FR-010/S2"
    test "a fast query under a kept parent is kept by default" do
      assert {:record_and_sample, _, _} = decide(sampler(), under(true), query(900))
    end

    @tag subject: "observability/FR-010/transaction-drops-a-fast-begin-or-commit-under"
    test "transaction drops a fast begin or commit under a parent, and keeps a select" do
      tier = sampler(%{ecto: :transaction})

      for op <- ["begin", "commit"],
          do:
            assert(
              {:drop, _, _} = decide(tier, under(true), query(900, %{"db.operation.name": op}))
            )

      assert {:record_and_sample, _, _} = decide(tier, under(true), query(900))
    end

    @tag subject: "observability/FR-010/all-drops-every-fast-query-under-a-parent"
    test "all drops every fast query under a parent, and keeps a slow one" do
      tier = sampler(%{ecto: :all})
      assert {:drop, _, _} = decide(tier, under(true), query(900))
      assert {:record_and_sample, _, _} = decide(tier, under(true), query(20_000))
    end
  end

  describe "observability/FR-010/S3" do
    @describetag scenario: "observability/FR-010/S3"

    @tag subject: "observability/FR-010/S3"
    test "a periodic job root is kept for one trace id in N, carrying SampleRate" do
      assert {:record_and_sample, [{"SampleRate", @rate}], _} =
               decide(sampler(), root(), job(@minutely), @rate * 7)

      assert {:drop, [], _} = decide(sampler(), root(), job(@minutely), @rate * 7 + 1)

      kept =
        Enum.count(1..2_000, fn _ ->
          match?(
            {:record_and_sample, _, _},
            decide(sampler(), root(), job(@minutely), :otel_id_generator.generate_trace_id())
          )
        end)

      assert kept in 60..150
    end

    @tag subject: "observability/FR-010/a-quarter-hourly-root-is-sampled-a-daily"
    test "a quarter-hourly root is sampled; a daily one, or any other job, is kept" do
      assert {:drop, _, _} = decide(sampler(), root(), job(inspect(__MODULE__.Quarterly)), 1)

      assert {:record_and_sample, [], _} =
               decide(sampler(), root(), job(inspect(__MODULE__.Daily)), 1)

      assert {:record_and_sample, [], _} =
               decide(sampler(), root(), job("Lagrange.Promoted.Asked"), 1)
    end

    @tag subject: "observability/FR-010/a-periodic-worker-s-job-under-a-parent"
    test "a periodic worker's job under a parent follows the parent" do
      assert {:record_and_sample, [], _} = decide(sampler(), under(true), job(@minutely), 1)
      assert {:drop, _, _} = decide(sampler(), under(false), job(@minutely), @rate)
    end
  end

  describe "observability/FR-010/S4" do
    @describetag scenario: "observability/FR-010/S4"

    @tag subject: "observability/FR-010/S4"
    test "a kept periodic root's children carry its SampleRate; a dropped root's are dropped" do
      {:record_and_sample, _, tracestate} = decide(sampler(), root(), job(@minutely), @rate)

      assert {:record_and_sample, [{"SampleRate", @rate}], _} =
               decide(sampler(), under(true, tracestate), %{"ash.action": "read"})

      assert {:drop, _, _} = decide(sampler(), under(false), %{"ash.action": "read"})
    end

    @tag subject: "observability/FR-010/a-kept-periodic-root-leaves-the-node-through"
    test "a kept periodic root leaves the node through Egress carrying SampleRate" do
      :otel_simple_processor.set_exporter(Lagrange.Tracing.Egress, {:otel_exporter_pid, self()})
      on_exit(fn -> :otel_simple_processor.set_exporter(:none) end)

      {:otel_tracer_default, default} = :opentelemetry.get_tracer()
      traced = {:otel_tracer_default, tracer(default, sampler: sampler(), id_generator: KeptIds)}

      :otel_tracer.start_span(:otel_ctx.new(), traced, "process default", %{
        kind: :consumer,
        attributes: job(@minutely)
      })
      |> :otel_span.end_span()

      assert_receive {:span, span(name: "process default", attributes: attributes)}
      exported = :otel_attributes.map(attributes)

      assert exported["SampleRate"] == @rate
      assert exported[:"oban.job.worker"] == @minutely
      assert MapSet.member?(Lagrange.Tracing.Egress.allowed_attributes(), "SampleRate")
    end
  end
end
