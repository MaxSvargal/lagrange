defmodule Lagrange.Engine.Harness.FakeConformanceTest do
  @moduledoc """
  The harness fake and the ModelAccess adapter answer the same contract, in
  the same run (`engine/FR-441`).
  """
  use ExUnit.Case, async: true
  use Lagrange.Ports.Conformance, port: :harness, adapter: Lagrange.Engine.Harness.Fake

  use Lagrange.Ports.Conformance,
    port: :harness,
    adapter: Lagrange.ModelAccess.EngineHarness,
    tier: :every_push

  # guards: engine/FR-441 -- the harness fake passes the contract the real adapter does

  alias Lagrange.Engine.Harness.Event
  alias Lagrange.Engine.Harness.Fake

  @init %{"type" => "system", "subtype" => "init", "claude_code_version" => "2.1.238"}
  @assistant %{"type" => "assistant", "message" => %{"content" => []}}
  @result %{"type" => "result", "subtype" => "success", "is_error" => false}

  for adapter <- [Fake, Lagrange.ModelAccess.EngineHarness] do
    describe inspect(adapter) do
      @adapter adapter

      @tag subject: "Lagrange.Engine.Harness/declares-harness-behaviour"
      test "declares the harness behaviour" do
        behaviours = Keyword.get_values(@adapter.module_info(:attributes), :behaviour)
        assert Lagrange.Engine.Harness in List.flatten(behaviours)
      end

      @tag subject: "Lagrange.Engine.Harness.Event/decodes-typed-json-line-refuses"
      test "decodes a typed JSON line and refuses anything else" do
        assert {:ok, %{"type" => "result"}} = @adapter.decode(Jason.encode!(@result))
        assert {:error, :unparseable} = @adapter.decode("not json at all")
      end

      @tag subject: "Lagrange.Engine.Harness.Event/translates-line-event-keeps-line"
      test "translates a line to an event that keeps the line whole" do
        assert %Event{kind: :init, subtype: "init", raw: @init} = @adapter.event(@init)

        assert %Event{kind: :assistant, subtype: nil, raw: @assistant} =
                 @adapter.event(@assistant)

        assert %Event{kind: :result, subtype: "success", raw: @result} = @adapter.event(@result)
      end

      @tag subject: "Lagrange.Engine.Harness.Event/folds-framed-lines-into-events"
      test "folds framed lines into events and skips what does not decode" do
        lines = [Jason.encode!(@init), "stderr noise", Jason.encode!(@result)]
        assert [%Event{kind: :init}, %Event{kind: :result}] = @adapter.fold(lines)
      end

      @tag subject: "Lagrange.Engine.Harness.Event/tells-terminal-line-apart"
      test "tells the terminal line apart" do
        assert @adapter.result_line?(@result)
        refute @adapter.result_line?(@assistant)
      end

      @tag subject: "Lagrange.Engine.Harness.Event/reads-child-s-version-off"
      test "reads the child's version off its init line" do
        assert @adapter.reported_version(@init) == "2.1.238"
        assert @adapter.reported_version(%{"type" => "system", "subtype" => "init"}) == :unknown
      end

      @tag subject: "Lagrange.Engine.Harness.Event/names-positive-grant-ceilings-text"
      test "names positive grant ceilings and the text blocks" do
        for scope <- [:variant, :run] do
          assert Enum.all?(@adapter.grant_ceilings(scope), fn {name, n} ->
                   is_binary(name) and is_integer(n) and n > 0
                 end)
        end

        assert "text" in @adapter.blocks()
      end
    end
  end

  @tag subject: "Lagrange.Engine.Harness.Event/fake-starts-spec-without-starting"
  test "the fake starts a spec without starting a process" do
    ports = Port.list()

    assert {:ok, events} = Fake.start(Fake.spec())
    assert [%Event{kind: :init} | _] = events
    assert %Event{kind: :result} = List.last(events)
    opened = Port.list() -- ports
    assert Enum.filter(opened, &(Port.info(&1, :connected) == {:connected, self()})) == []
  end
end
