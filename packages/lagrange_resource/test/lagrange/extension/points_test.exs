defmodule Lagrange.Extension.PointsTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Extension.Points

  @packages [
    id: "fixture-deployment/FR-0000",
    name: "host_packages",
    merge: :append,
    schema: :string
  ]

  @tag scenario: "platform/FR-266/S1"
  test "a host's packages add to the platform's" do
    contributions = [
      {:host, ["poppler-utils"]},
      {:product, ["qpdf", "zip"]},
      {{:extension, Fixture.Extension}, ["zip"]},
      {:kernel, ["git", "curl"]}
    ]

    assert Points.gather(@packages, contributions) ==
             {:ok, ["git", "curl", "zip", "qpdf", "poppler-utils"]}
  end

  @tag scenario: "platform/FR-266/S2"
  test "a conflicting map key is refused naming both" do
    point = [id: "fixture-platform/FR-0000", name: "queue_limits", merge: :merge]

    assert {:error, message} =
             Points.gather(point, [
               {{:extension, Fixture.First}, %{maintenance: 1}},
               {{:extension, Fixture.Second}, %{maintenance: 5}}
             ])

    assert message =~ "queue_limits"
    assert message =~ ":maintenance"
    assert message =~ "Fixture.First"
    assert message =~ "Fixture.Second"
  end

  @tag subject: "platform/FR-266/a-map-key-given-the-same-value-twice-is-not-a-conflict"
  test "a map key given the same value twice is not a conflict" do
    point = [id: "fixture-platform/FR-0000", merge: :merge]

    assert Points.gather(point, [
             {{:extension, Fixture.First}, %{a: 1}},
             {:product, %{a: 1, b: 2}}
           ]) == {:ok, %{a: 1, b: 2}}
  end

  @tag scenario: "platform/FR-266/S3"
  test "an invalid contribution names its field" do
    point = [
      id: "fixture-platform/FR-0000",
      name: "site",
      merge: :single,
      schema: {:map, [name: [type: :string]]}
    ]

    assert {:error, message} = Points.gather(point, [{:product, %{name: 42}}])
    assert message =~ "site"
    assert message =~ "product"
    assert message =~ "name"
    assert message =~ "string"
  end

  @tag subject: "platform/FR-266/a-second-single-value-is-refused-unless-its-layer-may-override"
  test "a second single value is refused unless its layer may override" do
    point = [id: "fixture-platform/FR-0000", name: "region", merge: :single]

    assert {:error, message} = Points.gather(point, [{:kernel, "a"}, {:host, "b"}])
    assert message =~ "kernel"
    assert message =~ "host"

    assert Points.gather(Keyword.put(point, :override, [:host]), [{:kernel, "a"}, {:host, "b"}]) ==
             {:ok, "b"}
  end

  @tag subject: "platform/FR-266/every-append-result-keeps-each-layer-s-entries-in-order"
  property "every :append result keeps each layer's entries in order" do
    layer = list_of(string(:alphanumeric, min_length: 1, max_length: 3), max_length: 6)

    check all(
            kernel <- layer,
            extension <- layer,
            product <- layer,
            host <- layer
          ) do
      {:ok, merged} =
        Points.gather(@packages, [
          {:product, product},
          {:kernel, kernel},
          {:host, host},
          {{:extension, Fixture.Extension}, extension}
        ])

      assert merged == Enum.uniq(kernel ++ extension ++ product ++ host)

      Enum.reduce([kernel, extension, product, host], [], fn entries, earlier ->
        assert Enum.all?(entries, &(&1 in merged))
        new = entries |> Enum.uniq() |> Enum.reject(&(&1 in earlier))
        assert Enum.filter(merged, &(&1 in new)) == new
        earlier ++ entries
      end)
    end
  end
end
