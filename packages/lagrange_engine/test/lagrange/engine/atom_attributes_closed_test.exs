defmodule Lagrange.Engine.AtomAttributesClosedTest do
  # protects: an atom stored as text names its closed set, so a read in a
  # fresh VM loads it instead of failing on an atom not yet created.
  use ExUnit.Case, async: true

  @tag scenario: "coding-loop/FR-234/S5"
  test "the experiment's stop code and a host row's unit are closed sets" do
    for {resource, name} <- [
          {Lagrange.Engine.Evals.Experiment, :stop_code},
          {Lagrange.Engine.HostConsumption, :unit}
        ] do
      attr = Ash.Resource.Info.attribute(resource, name)
      assert [_ | _] = attr.constraints[:one_of], "#{inspect(resource)}.#{name}"
    end
  end
end
