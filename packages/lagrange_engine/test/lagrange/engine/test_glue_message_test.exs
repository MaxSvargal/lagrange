defmodule Lagrange.Engine.TestGlueMessageTest do
  @moduledoc "A suite with no glue is told both config rows that name one (`platform/FR-379`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  @tag scenario: "platform/FR-379/S3"
  test "no glue and no examples product names the row to add for each" do
    with_config(:lagrange_engine, [{Lagrange.Engine.Test, []}])

    message =
      assert_raise(ArgumentError, fn -> Lagrange.Engine.Test.Glue.impl() end)
      |> Exception.message()

    assert message =~ "config :lagrange_test_kit, product: <module>"
    assert message =~ "config :lagrange_engine, Lagrange.Engine.Test, glue: <module>"
  end
end
