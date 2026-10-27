defmodule Lagrange.Resource.NamesNothingOutsideTest do
  @moduledoc "`platform/FR-004/S1`: the package names no `Axonn` module it does not define."
  use ExUnit.Case, async: true

  @tag scenario: "platform/FR-004/S1"
  test "every Axonn module named in the package is defined in it" do
    files = Path.wildcard(Path.expand("../../../lib/**/*.ex", __DIR__))
    assert files != []

    text = Enum.map_join(files, "\n", &File.read!/1)

    defined =
      for [_, name] <- Regex.scan(~r/defmodule\s+(Axonn[\w.]*)/, text),
          into: MapSet.new(),
          do: name

    named =
      for [name] <- Regex.scan(~r/\bAxonn(?:\.[A-Z]\w*)+/, text), into: MapSet.new(), do: name

    outside =
      Enum.reject(named, fn name ->
        String.starts_with?(name, "Lagrange.TestKit") or
          Enum.any?(defined, &(name == &1 or String.starts_with?(&1, name <> ".")))
      end)

    assert outside == []
    assert Application.get_application(Lagrange.Resource) == :lagrange_resource
    assert Application.get_application(Lagrange.Scope) == :lagrange_resource
  end
end
