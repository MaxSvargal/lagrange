defmodule Lagrange.Engine.Test.FixtureProductTest do
  @moduledoc "`testing/FR-312`: the fixture product a package test runs."
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Routes
  alias Lagrange.Engine.Test.FixtureProduct
  alias Lagrange.Engine.Test.Generators

  @tag scenario: "testing/FR-312/S1"
  test "its routes start at the first role, at a later role, or at none" do
    assert Routes.start(:report) == {:report_writer, nil}
    assert Routes.start(:signing) == {:report_signer, nil}
    assert Routes.start(:imported) == nil
    assert Routes.parked(:imported) =~ "imported"
    assert Enum.sort(FixtureProduct.Pipelines.route_names()) == [:imported, :report, :signing]
  end

  @tag scenario: "testing/FR-312/S2"
  test "a run on each unparked route starts where the route says" do
    assert Generators.run(route: :report).current_stage == :report_writer
    assert Generators.run(route: :signing).current_stage == :report_signer
    assert Generators.run(route: :fixture).route == :report
  end
end
