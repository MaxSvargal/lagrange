defmodule Lagrange.Engine.Profiles.LayerOrderTest do
  @moduledoc "The resolver's layer order and run-scoped layers (`agents/FR-275`, `engine/FR-428`)."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Pipeline.Dsl.Layer
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Layers

  @engine [:global, :route, :plan, :tenant, :escalated, :arm, :person]

  @tag subject: "Lagrange.Engine.Profiles.scope_ranks/0#engine"
  test "the engine's layers resolve in one fixed order, lowest first" do
    assert Profiles.scope_ranks() == Enum.with_index(@engine, &{&1, &2 + 1})
  end

  @tag subject: "Lagrange.Engine.Profiles.Layers.order/1#after"
  test "a declared layer lands right after the one it names" do
    order = Layers.order([%Layer{name: :reviewer, scope: :run, after: :global}])

    assert Keyword.keys(order) == [:global, :reviewer | tl(@engine)]
    assert order[:reviewer] == :run
  end

  @tag subject: "Lagrange.Engine.Profiles.Layers.order/1#unknown_after"
  test "a layer naming no known layer goes last" do
    order = Layers.order([%Layer{name: :reviewer, scope: :operator, after: :nowhere}])

    assert List.last(order) == {:reviewer, :operator}
  end

  @tag subject: "Lagrange.Engine.Profiles.run_scoped/0"
  test "the engine writes the run-scoped layers for one run" do
    assert Enum.sort(Profiles.run_scoped()) == [:escalated, :person]
  end

  @tag subject: "Lagrange.Engine.Profiles"
  test "every layer kind is a value a stored layer may carry" do
    values = Profiles.LayerKind.values()
    assert Enum.sort(values) == Enum.sort(Keyword.keys(Profiles.scope_ranks()))
  end
end
