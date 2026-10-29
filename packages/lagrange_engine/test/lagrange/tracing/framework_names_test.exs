defmodule Lagrange.Tracing.FrameworkNamesTest do
  @moduledoc "`observability/FR-011`: the framework's span and attribute names."

  # Sync: node_global -- the span exporter and the tracing switch
  use ExUnit.Case, async: false

  require Record

  Record.defrecordp(:span, Record.extract(:span, from_lib: "opentelemetry/include/otel_span.hrl"))

  alias Lagrange.Tracing.Egress

  defmodule Inner do
    @moduledoc false
    @behaviour :otel_exporter_traces

    @impl true
    def init(pid), do: {:ok, pid}

    @impl true
    def export(spans, resource, pid) do
      send(pid, {:exported, :ets.tab2list(spans), resource})
      :ok
    end

    @impl true
    def shutdown(_pid), do: :ok
  end

  setup do
    attached = {Lagrange.Tracing, :attached}
    previous = :persistent_term.get(attached, false)
    :persistent_term.put(attached, true)
    :otel_simple_processor.set_exporter(:otel_exporter_pid, self())

    on_exit(fn ->
      :otel_simple_processor.set_exporter(:none)
      :persistent_term.put(attached, previous)
    end)
  end

  defp export(span, resource) do
    table = :ets.new(__MODULE__, [:set, keypos: span(:span_id) + 1])
    :ets.insert(table, span)
    {:ok, inner} = Egress.init({Inner, self()})
    :ok = Egress.export(table, resource, inner)
    assert_receive {:exported, [exported], resource}
    {exported, resource}
  end

  defp attributes(span(attributes: attributes)), do: :otel_attributes.map(attributes)

  describe "observability/FR-011/S1" do
    @describetag scenario: "observability/FR-011/S1"

    @tag subject: "observability/FR-011/S1"
    test "a run's span names the framework and the resource names the product" do
      run_id = Ecto.UUID.generate()
      :ok = Lagrange.Tracing.run_root(%{id: run_id, pipeline: :build})

      assert_receive {:span, span(name: name) = root}
      assert name == "lagrange.flow.build.run"

      product = :otel_resource.create([{:"service.name", "axonn"}])
      {exported, resource} = export(root, product)

      assert span(exported, :name) == "lagrange.flow.build.run"

      assert {:"service.name", "axonn"} in :otel_attributes.map(
               :otel_resource.attributes(resource)
             )
    end
  end

  describe "observability/FR-011/S2" do
    @describetag scenario: "observability/FR-011/S2"

    @tag subject: "observability/FR-011/S2"
    test "a lagrange. attribute leaves the node, and its axonn. name only from the exporter" do
      Lagrange.Tracing.with_span("lagrange.test", %{"lagrange.run.id": "r1"}, fn ->
        Lagrange.Tracing.set_attributes(%{"lagrange.run_id": "r1", "axonn.step": "planted"})
      end)

      assert_receive {:span, span(name: "lagrange.test") = traced}
      assert attributes(traced)[:"lagrange.run_id"] == "r1"

      {exported, _} = export(traced, :otel_resource.create([]))

      assert attributes(exported) == %{:"lagrange.run_id" => "r1", "axonn.run_id" => "r1"}
    end
  end
end
