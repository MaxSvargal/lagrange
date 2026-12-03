defmodule Lagrange.Extension.DeprecatedPointTest do
  use ExUnit.Case, async: true

  alias Lagrange.Extension.Points

  @tag scenario: "platform/FR-269/S2"
  test "a deprecated point keeps working and warns once" do
    point = [
      id: "fixture-deployment/FR-0000",
      name: "fr269_s2_old_packages",
      merge: :append,
      deprecated: [
        replacement: "host_packages",
        removal: "2027-01-31",
        removal_task: "drop-old-packages 2.1"
      ]
    ]

    me = self()
    warn = &send(me, {:warned, &1})

    assert {:ok, ["git", "qpdf"]} =
             Points.gather(point, [{:kernel, ["git"]}, {:product, ["qpdf"]}], warn: warn)

    assert {:ok, ["git", "qpdf"]} =
             Points.gather(point, [{:kernel, ["git"]}, {:product, ["qpdf"]}], warn: warn)

    assert_received {:warned, message}
    assert message =~ "fr269_s2_old_packages"
    assert message =~ "host_packages"
    assert message =~ "drop-old-packages 2.1"
    refute_received {:warned, _}
  end
end
