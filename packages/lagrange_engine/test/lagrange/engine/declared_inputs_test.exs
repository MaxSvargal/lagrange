defmodule Lagrange.Engine.DeclaredInputsTest do
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Pipelines

  defmodule MediaSource do
    @behaviour Lagrange.Engine.PromptSource

    @impl true
    def declared(:editor), do: ["a", "b"]
    def declared(_role), do: []

    @impl true
    def inputs(:editor, %{clip: clip}), do: %{"a" => clip, "b" => [1, 2], "c" => "undeclared"}
    def inputs(role, _given), do: raise("asked for #{role}, which declares no inputs")
  end

  describe "platform/FR-036/S2" do
    @tag scenario: "platform/FR-036/S2"
    test "a role that declares inputs a and b gets exactly those, as one map" do
      assert Pipelines.declared_inputs(MediaSource, :editor, %{clip: "intro.mp4"}) ==
               %{"a" => "intro.mp4", "b" => [1, 2]}
    end

    @tag subject: "Lagrange.Engine.Pipelines.call/4#undeclared"
    test "a product that declares no optional readers is prompted without those fields" do
      assert Pipelines.declared_inputs(MediaSource, :narrator, %{}) == %{}
      assert Pipelines.call(MediaSource, :methods, [], []) == []
      assert Pipelines.call(MediaSource, :fields, [], []) == []
      assert Pipelines.call(MediaSource, :measures, [nil, []], %{}) == %{}
    end

    @tag subject: "Lagrange.Engine.Pipelines.declared_inputs/3#empty"
    test "an empty declared value is left out" do
      assert Pipelines.declared_inputs(MediaSource, :editor, %{clip: ""}) == %{"b" => [1, 2]}
    end

    @tag subject: "Lagrange.Engine.Pipelines.declared_inputs/3#no_source"
    test "no prompt source gives no inputs" do
      assert Pipelines.declared_inputs(nil, :editor, %{}) == %{}
    end
  end
end
